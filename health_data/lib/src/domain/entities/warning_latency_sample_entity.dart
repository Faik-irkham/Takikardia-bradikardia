import 'package:equatable/equatable.dart';

import 'arrhythmia_warning_entity.dart';
import 'health_metric_entity.dart';

/// Cara sampel latensi terpicu.
enum SampleTriggerMode {
  /// Sampel direkam otomatis karena ada data baru dari Health Connect.
  /// Tidak peduli warning aktif atau tidak — cocok untuk pengujian latensi
  /// saat subjek sehat.
  newMetric,

  /// Sampel terjadi tepat setelah pengguna menekan tombol "Mulai Percobaan".
  /// Dipakai untuk uji terkontrol (Tabel 2 ilmiah).
  manualTrial,

  /// Sampel terjadi karena warning aktif benar-benar berubah.
  /// Dipakai untuk audit reaksi aplikasi terhadap anomali klinis.
  warningChange,
}

/// Satu sampel pengukuran latensi sinkronisasi.
///
/// Mengukur waktu dari timestamp data tercatat di smartwatch/OEM
/// (hadir di Health Connect sebagai `timestamp`) hingga aplikasi
/// menampilkannya di UI.
///
/// Komponen latensi:
///   1. [oemToHealthConnectLatency]: delay sinkronisasi wearable → Health
///      Connect + interval polling aplikasi.
///   2. [healthConnectToAppLatency]: overhead pemrosesan internal (fetch →
///      emit state UI).
///   3. [endToEndLatency]: total dari timestamp sensor sampai UI update.
class WarningLatencySampleEntity extends Equatable {
  const WarningLatencySampleEntity({
    required this.id,
    required this.triggerMetricTimestamp,
    required this.triggerMetricType,
    required this.triggerMetricValue,
    required this.fetchCompletedAt,
    required this.warningDisplayedAt,
    required this.triggerMode,
    this.warningLevel = ArrhythmiaWarningLevel.none,
    this.warningCategories = const <ArrhythmiaWarningCategory>{},
    this.reasonsCount = 0,
  });

  /// Timestamp pencatatan (unik lokal).
  final DateTime id;

  /// Timestamp data pemicu di Health Connect (saat sensor mencatatnya).
  final DateTime triggerMetricTimestamp;

  /// Tipe metrik pemicu.
  final HealthMetricType triggerMetricType;

  /// Nilai metrik pemicu.
  final double triggerMetricValue;

  /// Saat aplikasi selesai fetch dari Health Connect.
  final DateTime fetchCompletedAt;

  /// Saat state UI (warning / data baru) tampil.
  final DateTime warningDisplayedAt;

  /// Penyebab sampel tercatat (lihat [SampleTriggerMode]).
  final SampleTriggerMode triggerMode;

  /// Level peringatan (jika ada). Untuk sampel `newMetric` tanpa anomali,
  /// nilainya [ArrhythmiaWarningLevel.none].
  final ArrhythmiaWarningLevel warningLevel;

  /// Kategori klinis yang aktif (boleh kosong bila belum ada peringatan).
  final Set<ArrhythmiaWarningCategory> warningCategories;

  /// Jumlah alasan yang dilampirkan pada peringatan (0 bila tidak ada).
  final int reasonsCount;

  // ─── Perhitungan latensi ───────────────────────────────────────────────────

  Duration get oemToHealthConnectLatency =>
      fetchCompletedAt.difference(triggerMetricTimestamp);

  Duration get healthConnectToAppLatency =>
      warningDisplayedAt.difference(fetchCompletedAt);

  Duration get endToEndLatency =>
      warningDisplayedAt.difference(triggerMetricTimestamp);

  bool get isValid =>
      !triggerMetricTimestamp.isAfter(warningDisplayedAt) &&
      !endToEndLatency.isNegative;

  bool get hasWarning => warningLevel != ArrhythmiaWarningLevel.none;

  /// Label gabungan kategori (siap pakai di UI).
  String get categoriesLabel {
    if (warningCategories.isEmpty) return '—';
    return warningCategories.map(categoryLabel).join(' + ');
  }

  /// Label ringkas mode pemicu untuk UI.
  String get triggerModeLabel {
    return switch (triggerMode) {
      SampleTriggerMode.newMetric => 'Data baru',
      SampleTriggerMode.manualTrial => 'Percobaan manual',
      SampleTriggerMode.warningChange => 'Perubahan warning',
    };
  }

  Map<String, dynamic> toJson() => {
        'id': id.toIso8601String(),
        'trigger_mode': triggerMode.name,
        'trigger_metric_timestamp': triggerMetricTimestamp.toIso8601String(),
        'trigger_metric_type': triggerMetricType.name,
        'trigger_metric_value': triggerMetricValue,
        'fetch_completed_at': fetchCompletedAt.toIso8601String(),
        'warning_displayed_at': warningDisplayedAt.toIso8601String(),
        'warning_level': warningLevel.name,
        'warning_categories':
            warningCategories.map((c) => c.name).toList(growable: false),
        'reasons_count': reasonsCount,
        'oem_to_health_connect_ms': oemToHealthConnectLatency.inMilliseconds,
        'health_connect_to_app_ms': healthConnectToAppLatency.inMilliseconds,
        'end_to_end_ms': endToEndLatency.inMilliseconds,
      };

  factory WarningLatencySampleEntity.fromJson(Map<String, dynamic> json) {
    return WarningLatencySampleEntity(
      id: DateTime.parse(json['id'] as String),
      triggerMetricTimestamp:
          DateTime.parse(json['trigger_metric_timestamp'] as String),
      triggerMetricType: HealthMetricType.values.firstWhere(
        (e) => e.name == json['trigger_metric_type'],
        orElse: () => HealthMetricType.heartRate,
      ),
      triggerMetricValue: (json['trigger_metric_value'] as num).toDouble(),
      fetchCompletedAt: DateTime.parse(json['fetch_completed_at'] as String),
      warningDisplayedAt:
          DateTime.parse(json['warning_displayed_at'] as String),
      triggerMode: SampleTriggerMode.values.firstWhere(
        (e) => e.name == json['trigger_mode'],
        orElse: () => SampleTriggerMode.newMetric,
      ),
      warningLevel: ArrhythmiaWarningLevel.values.firstWhere(
        (e) => e.name == json['warning_level'],
        orElse: () => ArrhythmiaWarningLevel.none,
      ),
      warningCategories: (json['warning_categories'] as List<dynamic>?)
              ?.map(
                (name) => ArrhythmiaWarningCategory.values.firstWhere(
                  (e) => e.name == name,
                  orElse: () => ArrhythmiaWarningCategory.arrhythmia,
                ),
              )
              .toSet() ??
          const <ArrhythmiaWarningCategory>{},
      reasonsCount: (json['reasons_count'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [
        id,
        triggerMetricTimestamp,
        triggerMetricType,
        triggerMetricValue,
        fetchCompletedAt,
        warningDisplayedAt,
        triggerMode,
        warningLevel,
        warningCategories,
        reasonsCount,
      ];

  /// Memilih metrik terbaru dari tipe yang relevan untuk latensi.
  static HealthMetricEntity? pickTriggerMetric(
    List<HealthMetricEntity> metrics,
  ) {
    const triggerTypes = {
      HealthMetricType.heartRate,
      HealthMetricType.oxygenSaturation,
      HealthMetricType.bodyTemperature,
      HealthMetricType.steps,
      HealthMetricType.activeCalories,
    };

    HealthMetricEntity? latest;
    for (final metric in metrics) {
      if (!triggerTypes.contains(metric.type)) continue;
      if (latest == null || metric.timestamp.isAfter(latest.timestamp)) {
        latest = metric;
      }
    }
    return latest;
  }
}
