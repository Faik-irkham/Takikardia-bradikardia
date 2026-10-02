import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/entities/arrhythmia_warning_entity.dart';
import '../../domain/entities/health_metric_entity.dart';
import '../../domain/entities/warning_latency_sample_entity.dart';
import 'local_cache_service.dart';

/// Pelacak latensi sinkronisasi.
///
/// Mengukur waktu dari data tercatat di smartwatch/OEM (timestamp yang
/// tersimpan di Health Connect) sampai data tersebut tampil di UI aplikasi.
///
/// Tracker memiliki dua mode perekaman:
///
///   1. **Otomatis (`newMetric`)** — setiap kali aplikasi menerima metrik baru
///      dari Health Connect (timestamp lebih baru dari sampel sebelumnya),
///      satu sampel langsung dicatat. Ini membuat pengujian latensi tetap
///      bisa dilakukan walau pengguna sehat dan tidak memicu warning.
///
///   2. **Manual (`manualTrial`)** — pengguna menekan tombol "Mulai
///      Percobaan", tracker menunggu data baru berikutnya dan menandai
///      sampel itu sebagai percobaan terkontrol untuk tabel ilmiah.
///
/// Bila saat sampel direkam kebetulan sedang ada warning aktif dengan
/// level/kategori yang berubah, sampel itu ditandai ekstra sebagai
/// `warningChange` (overrides mode default) untuk audit klinis.
///
/// Sampel disimpan secara otomatis ke SharedPreferences setiap kali ada
/// sampel baru, sehingga data tidak hilang saat aplikasi ditutup.
class WarningLatencyTracker {
  WarningLatencyTracker({int historyLimit = 500})
      : _historyLimit = historyLimit;

  final int _historyLimit;
  final List<WarningLatencySampleEntity> _samples = [];
  final StreamController<WarningLatencySampleEntity> _controller =
      StreamController<WarningLatencySampleEntity>.broadcast();

  bool _loaded = false;

  Stream<WarningLatencySampleEntity> get sampleStream => _controller.stream;

  List<WarningLatencySampleEntity> get samples => List.unmodifiable(_samples);

  WarningLatencySampleEntity? get lastSample =>
      _samples.isEmpty ? null : _samples.last;

  /// Apakah data sudah dimuat dari cache.
  bool get isLoaded => _loaded;

  // State dedup.
  DateTime? _lastRecordedTriggerTimestamp;
  ArrhythmiaWarningLevel _lastSeenLevel = ArrhythmiaWarningLevel.none;
  Set<ArrhythmiaWarningCategory> _lastSeenCategories =
      const <ArrhythmiaWarningCategory>{};

  // Flag percobaan manual yang menunggu metrik baru berikutnya.
  bool _pendingManualTrial = false;

  /// Muat sampel dari cache lokal. Dipanggil sekali saat inisialisasi.
  Future<void> loadFromCache() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final cached = await LocalCacheService.instance.loadLatencySamples();
      if (cached.isNotEmpty) {
        _samples.addAll(cached);
        // Restore dedup state dari sampel terakhir.
        final last = _samples.last;
        _lastRecordedTriggerTimestamp = last.triggerMetricTimestamp;
        _lastSeenLevel = last.warningLevel;
        _lastSeenCategories = Set.unmodifiable(last.warningCategories);
        debugPrint(
          '[WarningLatencyTracker] ${cached.length} sampel dimuat dari cache.',
        );
      }
    } catch (e) {
      debugPrint('[WarningLatencyTracker] Gagal muat cache: $e');
    }
  }

  /// Simpan sampel ke cache lokal (fire-and-forget).
  void _persistSamples() {
    LocalCacheService.instance.saveLatencySamples(_samples);
  }

  /// Tandai bahwa sampel berikutnya harus dianggap percobaan manual.
  ///
  /// Setelah dipanggil, sampel baru pertama yang dicatat akan memakai
  /// mode [SampleTriggerMode.manualTrial]. Flag dipadamkan otomatis
  /// setelah sampel tersebut direkam.
  void armManualTrial() {
    _pendingManualTrial = true;
    debugPrint(
      '[WarningLatencyTracker] Menunggu data baru untuk percobaan manual…',
    );
  }

  bool get isManualTrialArmed => _pendingManualTrial;

  void cancelManualTrial() {
    _pendingManualTrial = false;
  }

  /// Dipanggil oleh `HealthSyncBloc` setiap kali fetch dari Health Connect
  /// selesai. Mencoba merekam sampel; noop bila tidak ada metrik baru.
  void onFetchCompleted({
    required List<HealthMetricEntity> metrics,
    required DateTime fetchCompletedAt,
    required DateTime uiEmittedAt,
    required ArrhythmiaWarningEntity warning,
  }) {
    final trigger = WarningLatencySampleEntity.pickTriggerMetric(metrics);
    if (trigger == null) {
      return;
    }

    // Dedup: timestamp metrik harus lebih baru dari yang terakhir direkam.
    final isNewer = _lastRecordedTriggerTimestamp == null ||
        trigger.timestamp.isAfter(_lastRecordedTriggerTimestamp!);

    // Cek apakah status warning berubah.
    final warningChanged = warning.hasAlert &&
        (warning.level != _lastSeenLevel ||
            !_setEquals(warning.categories, _lastSeenCategories));

    // Sampel direkam jika: ada data baru, percobaan manual menunggu, atau
    // warning baru berubah meski timestamp metrik sama.
    if (!isNewer && !warningChanged && !_pendingManualTrial) {
      return;
    }

    SampleTriggerMode mode;
    if (_pendingManualTrial) {
      mode = SampleTriggerMode.manualTrial;
      _pendingManualTrial = false;
    } else if (warningChanged) {
      mode = SampleTriggerMode.warningChange;
    } else {
      mode = SampleTriggerMode.newMetric;
    }

    final sample = WarningLatencySampleEntity(
      id: uiEmittedAt,
      triggerMetricTimestamp: trigger.timestamp,
      triggerMetricType: trigger.type,
      triggerMetricValue: trigger.value,
      fetchCompletedAt: fetchCompletedAt,
      warningDisplayedAt: uiEmittedAt,
      triggerMode: mode,
      warningLevel: warning.level,
      warningCategories: Set.unmodifiable(warning.categories),
      reasonsCount: warning.reasons.length,
    );

    if (!sample.isValid) {
      debugPrint(
        '[WarningLatencyTracker] Sampel invalid (clock skew?), diabaikan.',
      );
      return;
    }

    _samples.add(sample);
    if (_samples.length > _historyLimit) {
      _samples.removeAt(0);
    }

    _lastRecordedTriggerTimestamp = trigger.timestamp;
    _lastSeenLevel = warning.level;
    _lastSeenCategories = Set.unmodifiable(warning.categories);

    _controller.add(sample);
    _persistSamples();

    debugPrint(
      '[WarningLatencyTracker] Sampel #${_samples.length} (${sample.triggerModeLabel}): '
      'e2e=${sample.endToEndLatency.inSeconds}s, '
      'trigger=${sample.triggerMetricType.name} '
      '${sample.triggerMetricValue.toStringAsFixed(1)}',
    );
  }

  // ─── Statistik agregat ─────────────────────────────────────────────────────

  double get averageEndToEndSeconds =>
      _average(_samples, (s) => s.endToEndLatency.inMilliseconds) / 1000.0;

  double get averageOemToHealthConnectSeconds => _average(
        _samples,
        (s) => s.oemToHealthConnectLatency.inMilliseconds,
      ) /
      1000.0;

  double get averageHealthConnectToAppMs => _average(
        _samples,
        (s) => s.healthConnectToAppLatency.inMilliseconds,
      );

  double get minEndToEndSeconds {
    if (_samples.isEmpty) return 0;
    final minMs = _samples
        .map((s) => s.endToEndLatency.inMilliseconds)
        .reduce((a, b) => a < b ? a : b);
    return minMs / 1000.0;
  }

  double get maxEndToEndSeconds {
    if (_samples.isEmpty) return 0;
    final maxMs = _samples
        .map((s) => s.endToEndLatency.inMilliseconds)
        .reduce((a, b) => a > b ? a : b);
    return maxMs / 1000.0;
  }

  double endToEndPercentileSeconds(double percentile) {
    if (_samples.isEmpty) return 0;
    final sorted = _samples
        .map((s) => s.endToEndLatency.inMilliseconds)
        .toList()
      ..sort();
    final index = ((percentile / 100) * (sorted.length - 1)).round();
    return sorted[index.clamp(0, sorted.length - 1)] / 1000.0;
  }

  // ─── Statistik per kategori klinis ─────────────────────────────────────────

  List<WarningLatencySampleEntity> samplesOf(
    ArrhythmiaWarningCategory category,
  ) {
    return _samples
        .where((s) => s.warningCategories.contains(category))
        .toList(growable: false);
  }

  CategoryLatencyStats statsOf(ArrhythmiaWarningCategory category) {
    final list = samplesOf(category);
    if (list.isEmpty) return CategoryLatencyStats.empty(category);
    final durations =
        list.map((s) => s.endToEndLatency.inMilliseconds).toList()..sort();
    final sum = durations.fold<int>(0, (a, b) => a + b);
    final mean = sum / durations.length;
    final median = durations[durations.length ~/ 2];
    return CategoryLatencyStats(
      category: category,
      sampleCount: list.length,
      averageMs: mean,
      medianMs: median.toDouble(),
      minMs: durations.first.toDouble(),
      maxMs: durations.last.toDouble(),
    );
  }

  List<CategoryLatencyStats> get allCategoryStats =>
      ArrhythmiaWarningCategory.values
          .map(statsOf)
          .toList(growable: false);

  // ─── Filter sampel per mode ────────────────────────────────────────────────

  /// Sampel hasil percobaan manual saja (untuk Tabel 2 ilmiah).
  List<WarningLatencySampleEntity> get manualTrialSamples => _samples
      .where((s) => s.triggerMode == SampleTriggerMode.manualTrial)
      .toList(growable: false);

  /// Sampel otomatis (data baru masuk).
  List<WarningLatencySampleEntity> get autoSamples => _samples
      .where((s) => s.triggerMode == SampleTriggerMode.newMetric)
      .toList(growable: false);

  // ─── Internal helpers ──────────────────────────────────────────────────────

  double _average(
    List<WarningLatencySampleEntity> list,
    int Function(WarningLatencySampleEntity) selector,
  ) {
    if (list.isEmpty) return 0;
    final sum = list.map(selector).fold<int>(0, (a, b) => a + b);
    return sum / list.length;
  }

  bool _setEquals(Set<Object?> a, Set<Object?> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final item in a) {
      if (!b.contains(item)) return false;
    }
    return true;
  }

  // ─── Housekeeping ──────────────────────────────────────────────────────────

  void clear() {
    _samples.clear();
    _lastRecordedTriggerTimestamp = null;
    _lastSeenLevel = ArrhythmiaWarningLevel.none;
    _lastSeenCategories = const <ArrhythmiaWarningCategory>{};
    _pendingManualTrial = false;
    _persistSamples();
  }

  Map<String, dynamic> export() {
    return {
      'sample_count': _samples.length,
      'manual_trial_count': manualTrialSamples.length,
      'auto_sample_count': autoSamples.length,
      'average_end_to_end_seconds': averageEndToEndSeconds,
      'average_oem_to_health_connect_seconds':
          averageOemToHealthConnectSeconds,
      'average_health_connect_to_app_ms': averageHealthConnectToAppMs,
      'min_end_to_end_seconds': minEndToEndSeconds,
      'max_end_to_end_seconds': maxEndToEndSeconds,
      'p50_end_to_end_seconds': endToEndPercentileSeconds(50),
      'p95_end_to_end_seconds': endToEndPercentileSeconds(95),
      'per_category': {
        for (final stats in allCategoryStats) stats.category.name: {
          'sample_count': stats.sampleCount,
          'average_ms': stats.averageMs,
          'median_ms': stats.medianMs,
          'min_ms': stats.minMs,
          'max_ms': stats.maxMs,
        },
      },
      'samples': _samples.map((s) => s.toJson()).toList(),
    };
  }

  String exportCsv() {
    final buffer = StringBuffer()
      ..writeln(
        'id,trigger_mode,trigger_timestamp,trigger_type,trigger_value,'
        'fetch_completed_at,warning_displayed_at,warning_level,categories,'
        'reasons_count,oem_to_hc_seconds,hc_to_app_ms,end_to_end_seconds',
      );
    for (final s in _samples) {
      final cats = s.warningCategories.map((c) => c.name).join('|');
      buffer.writeln(
        '${s.id.toIso8601String()},'
        '${s.triggerMode.name},'
        '${s.triggerMetricTimestamp.toIso8601String()},'
        '${s.triggerMetricType.name},'
        '${s.triggerMetricValue},'
        '${s.fetchCompletedAt.toIso8601String()},'
        '${s.warningDisplayedAt.toIso8601String()},'
        '${s.warningLevel.name},'
        '$cats,'
        '${s.reasonsCount},'
        '${s.oemToHealthConnectLatency.inMilliseconds / 1000.0},'
        '${s.healthConnectToAppLatency.inMilliseconds},'
        '${s.endToEndLatency.inMilliseconds / 1000.0}',
      );
    }
    return buffer.toString();
  }

  void dispose() {
    _controller.close();
  }
}

/// Statistik latensi end-to-end untuk satu kategori klinis.
class CategoryLatencyStats {
  const CategoryLatencyStats({
    required this.category,
    required this.sampleCount,
    required this.averageMs,
    required this.medianMs,
    required this.minMs,
    required this.maxMs,
  });

  const CategoryLatencyStats.empty(this.category)
      : sampleCount = 0,
        averageMs = 0,
        medianMs = 0,
        minMs = 0,
        maxMs = 0;

  final ArrhythmiaWarningCategory category;
  final int sampleCount;
  final double averageMs;
  final double medianMs;
  final double minMs;
  final double maxMs;

  double get averageSeconds => averageMs / 1000.0;
  double get medianSeconds => medianMs / 1000.0;
  double get minSeconds => minMs / 1000.0;
  double get maxSeconds => maxMs / 1000.0;

  bool get isEmpty => sampleCount == 0;
}
