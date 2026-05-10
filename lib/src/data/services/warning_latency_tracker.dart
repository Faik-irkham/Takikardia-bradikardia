import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/entities/arrhythmia_warning_entity.dart';
import '../../domain/entities/health_metric_entity.dart';
import '../../domain/entities/warning_latency_sample_entity.dart';

/// Pelacak latensi peringatan end-to-end.
///
/// Tujuan: mengukur berapa lama peringatan (warning) muncul di aplikasi,
/// dihitung sejak data pemicu tercatat di Health Connect (hasil sinkronisasi
/// aplikasi OEM seperti Samsung Health, Mi Fit, dll) sampai warning tampil
/// di UI.
///
/// Tracker melakukan deduplication agar satu warning tidak tercatat berkali-kali
/// selama auto-refresh polling terus berjalan. Sebuah sampel baru hanya dicatat
/// jika salah satu dari hal berikut terjadi:
///   - Level warning berubah.
///   - Kumpulan kategori klinis (takikardia / bradikardia / aritmia) berubah.
///   - Metrik pemicu memiliki timestamp yang lebih baru dari sampel sebelumnya.
class WarningLatencyTracker {
  WarningLatencyTracker({int historyLimit = 200})
      : _historyLimit = historyLimit;

  final int _historyLimit;
  final List<WarningLatencySampleEntity> _samples = [];
  final StreamController<WarningLatencySampleEntity> _controller =
      StreamController<WarningLatencySampleEntity>.broadcast();

  /// Stream sampel baru (dedupe, hanya saat warning benar-benar berubah).
  Stream<WarningLatencySampleEntity> get sampleStream => _controller.stream;

  /// Riwayat sampel latensi (tidak dapat dimodifikasi dari luar).
  List<WarningLatencySampleEntity> get samples => List.unmodifiable(_samples);

  /// Sampel terakhir yang tercatat, atau null bila belum ada.
  WarningLatencySampleEntity? get lastSample =>
      _samples.isEmpty ? null : _samples.last;

  // State untuk deduplication.
  ArrhythmiaWarningLevel _lastRecordedLevel = ArrhythmiaWarningLevel.none;
  Set<ArrhythmiaWarningCategory> _lastRecordedCategories =
      const <ArrhythmiaWarningCategory>{};
  DateTime? _lastRecordedTriggerTimestamp;

  /// Dipanggil oleh [HealthSyncBloc] setiap kali warning selesai dievaluasi.
  ///
  /// [warning] — hasil assessment arrhythmia.
  /// [metrics] — seluruh metrik yang dipakai untuk assessment.
  /// [fetchCompletedAt] — waktu aplikasi selesai fetch dari Health Connect.
  /// [warningDisplayedAt] — waktu state warning di-emit ke UI.
  void onWarningEvaluated({
    required ArrhythmiaWarningEntity warning,
    required List<HealthMetricEntity> metrics,
    required DateTime fetchCompletedAt,
    required DateTime warningDisplayedAt,
  }) {
    // Jika tidak ada alert aktif, tidak ada warning yang diukur.
    if (!warning.hasAlert) {
      // Reset tracking state saat tidak ada alert, sehingga warning
      // berikutnya dianggap sampel baru.
      _lastRecordedLevel = ArrhythmiaWarningLevel.none;
      _lastRecordedCategories = const <ArrhythmiaWarningCategory>{};
      _lastRecordedTriggerTimestamp = null;
      return;
    }

    final trigger = WarningLatencySampleEntity.pickTriggerMetric(metrics);
    if (trigger == null) {
      debugPrint(
        '[WarningLatencyTracker] Warning aktif namun tidak ada metrik pemicu valid',
      );
      return;
    }

    // Dedup: lewati jika level sama, kategori sama, DAN timestamp pemicu
    // tidak lebih baru dari sebelumnya.
    final isSameLevel = warning.level == _lastRecordedLevel;
    final isSameCategories =
        _setEquals(warning.categories, _lastRecordedCategories);
    final isNotNewerTrigger = _lastRecordedTriggerTimestamp != null &&
        !trigger.timestamp.isAfter(_lastRecordedTriggerTimestamp!);

    if (isSameLevel && isSameCategories && isNotNewerTrigger) {
      return;
    }

    final sample = WarningLatencySampleEntity(
      id: warningDisplayedAt,
      triggerMetricTimestamp: trigger.timestamp,
      triggerMetricType: trigger.type,
      triggerMetricValue: trigger.value,
      fetchCompletedAt: fetchCompletedAt,
      warningDisplayedAt: warningDisplayedAt,
      warningLevel: warning.level,
      warningCategories: Set.unmodifiable(warning.categories),
      reasonsCount: warning.reasons.length,
    );

    if (!sample.isValid) {
      debugPrint(
        '[WarningLatencyTracker] Sampel invalid (clock skew?), diabaikan: '
        'trigger=${sample.triggerMetricTimestamp}, '
        'displayed=${sample.warningDisplayedAt}',
      );
      return;
    }

    _samples.add(sample);
    if (_samples.length > _historyLimit) {
      _samples.removeAt(0);
    }

    _lastRecordedLevel = warning.level;
    _lastRecordedCategories = Set.unmodifiable(warning.categories);
    _lastRecordedTriggerTimestamp = trigger.timestamp;

    _controller.add(sample);

    debugPrint(
      '[WarningLatencyTracker] Sampel baru: '
      'level=${sample.warningLevel.name}, '
      'cats=${sample.categoriesLabel}, '
      'e2e=${sample.endToEndLatency.inSeconds}s, '
      'oem→HC=${sample.oemToHealthConnectLatency.inSeconds}s, '
      'HC→app=${sample.healthConnectToAppLatency.inMilliseconds}ms',
    );
  }

  // ─── Statistik agregat ─────────────────────────────────────────────────────

  /// Rata-rata latensi end-to-end (detik) untuk seluruh sampel.
  double get averageEndToEndSeconds =>
      _averageEndToEndSecondsOf(_samples);

  /// Rata-rata latensi OEM → Health Connect (detik).
  double get averageOemToHealthConnectSeconds => _average(
        _samples,
        (s) => s.oemToHealthConnectLatency.inMilliseconds,
      ) /
      1000.0;

  /// Rata-rata latensi Health Connect → App (milidetik).
  double get averageHealthConnectToAppMs => _average(
        _samples,
        (s) => s.healthConnectToAppLatency.inMilliseconds,
      );

  /// Latensi end-to-end minimum (detik).
  double get minEndToEndSeconds {
    if (_samples.isEmpty) return 0;
    final minMs = _samples
        .map((s) => s.endToEndLatency.inMilliseconds)
        .reduce((a, b) => a < b ? a : b);
    return minMs / 1000.0;
  }

  /// Latensi end-to-end maksimum (detik).
  double get maxEndToEndSeconds {
    if (_samples.isEmpty) return 0;
    final maxMs = _samples
        .map((s) => s.endToEndLatency.inMilliseconds)
        .reduce((a, b) => a > b ? a : b);
    return maxMs / 1000.0;
  }

  /// Persentil end-to-end (0–100).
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

  /// Sampel yang mengandung kategori tertentu.
  List<WarningLatencySampleEntity> samplesOf(
    ArrhythmiaWarningCategory category,
  ) {
    return _samples
        .where((s) => s.warningCategories.contains(category))
        .toList(growable: false);
  }

  /// Statistik latensi end-to-end untuk satu kategori.
  CategoryLatencyStats statsOf(ArrhythmiaWarningCategory category) {
    final list = samplesOf(category);
    if (list.isEmpty) {
      return CategoryLatencyStats.empty(category);
    }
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

  /// Statistik untuk semua kategori yang terdefinisi.
  List<CategoryLatencyStats> get allCategoryStats =>
      ArrhythmiaWarningCategory.values
          .map(statsOf)
          .toList(growable: false);

  // ─── Internal ──────────────────────────────────────────────────────────────

  double _averageEndToEndSecondsOf(List<WarningLatencySampleEntity> list) {
    if (list.isEmpty) return 0;
    return _average(list, (s) => s.endToEndLatency.inMilliseconds) / 1000.0;
  }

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

  /// Hapus seluruh riwayat & reset state dedup.
  void clear() {
    _samples.clear();
    _lastRecordedLevel = ArrhythmiaWarningLevel.none;
    _lastRecordedCategories = const <ArrhythmiaWarningCategory>{};
    _lastRecordedTriggerTimestamp = null;
    debugPrint('[WarningLatencyTracker] History dibersihkan');
  }

  /// Ekspor data untuk disalin/dibagikan (misal ditempel ke Google Sheet).
  Map<String, dynamic> export() {
    return {
      'sample_count': _samples.length,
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

  /// Ekspor dalam format CSV agar mudah disalin ke spreadsheet.
  String exportCsv() {
    final buffer = StringBuffer()
      ..writeln(
        'id,trigger_timestamp,trigger_type,trigger_value,'
        'fetch_completed_at,warning_displayed_at,warning_level,categories,'
        'reasons_count,oem_to_hc_seconds,hc_to_app_ms,end_to_end_seconds',
      );
    for (final s in _samples) {
      final cats =
          s.warningCategories.map((c) => c.name).join('|'); // join with '|'
      buffer.writeln(
        '${s.id.toIso8601String()},'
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
