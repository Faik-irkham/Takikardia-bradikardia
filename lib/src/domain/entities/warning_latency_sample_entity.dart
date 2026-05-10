import 'package:equatable/equatable.dart';

import 'arrhythmia_warning_entity.dart';
import 'health_metric_entity.dart';

/// Satu sampel pengukuran latensi peringatan.
///
/// Mengukur waktu dari timestamp data memicu di Health Connect
/// (hasil sinkronisasi aplikasi OEM seperti Samsung Health, Mi Fit, dll)
/// hingga warning muncul di UI aplikasi.
///
/// Komponen latensi:
///   1. [oemToHealthConnectLatency]: dari timestamp pembacaan sensor
///      sampai data tersedia di Health Connect (tidak dapat diukur langsung
///      oleh aplikasi, hanya diestimasi berdasarkan `timestamp` data).
///   2. [healthConnectToAppLatency]: dari saat data tersedia di Health Connect
///      (waktu app melakukan fetch dan menerima data) sampai warning muncul
///      di UI. Ini adalah bagian yang murni kontrol aplikasi.
///   3. [endToEndLatency]: total dari timestamp sensor → warning tampil.
class WarningLatencySampleEntity extends Equatable {
  const WarningLatencySampleEntity({
    required this.id,
    required this.triggerMetricTimestamp,
    required this.triggerMetricType,
    required this.triggerMetricValue,
    required this.fetchCompletedAt,
    required this.warningDisplayedAt,
    required this.warningLevel,
    required this.warningCategories,
    required this.reasonsCount,
  });

  /// Timestamp pencatatan (untuk urutan / identifier unik lokal).
  final DateTime id;

  /// Timestamp data yang memicu warning (dicatat oleh aplikasi OEM/
  /// Health Connect). Ini adalah titik awal: saat sensor mencatat anomali.
  final DateTime triggerMetricTimestamp;

  /// Tipe metrik pemicu (heart rate / SpO2 / body temperature).
  final HealthMetricType triggerMetricType;

  /// Nilai metrik pemicu (bpm / % / °C).
  final double triggerMetricValue;

  /// Saat aplikasi selesai menerima data dari Health Connect.
  final DateTime fetchCompletedAt;

  /// Saat warning ditampilkan di UI (state di-emit).
  final DateTime warningDisplayedAt;

  /// Level peringatan yang muncul.
  final ArrhythmiaWarningLevel warningLevel;

  /// Kategori klinis yang muncul (takikardia / bradikardia / aritmia).
  /// Bisa kosong jika peringatan hanya dipicu SpO2 atau suhu tubuh.
  final Set<ArrhythmiaWarningCategory> warningCategories;

  /// Jumlah alasan yang dilampirkan pada peringatan.
  final int reasonsCount;

  // ─── Perhitungan latensi ───────────────────────────────────────────────────

  /// Waktu dari sensor OEM sampai data tersedia di Health Connect.
  ///
  /// Diestimasi sebagai: [fetchCompletedAt] - [triggerMetricTimestamp].
  /// Nilai ini mencakup delay sinkronisasi perangkat (wearable → app OEM →
  /// Health Connect) ditambah interval polling aplikasi kita.
  Duration get oemToHealthConnectLatency =>
      fetchCompletedAt.difference(triggerMetricTimestamp);

  /// Waktu dari data diterima aplikasi sampai warning muncul di UI.
  ///
  /// Murni overhead pemrosesan internal aplikasi.
  Duration get healthConnectToAppLatency =>
      warningDisplayedAt.difference(fetchCompletedAt);

  /// Total end-to-end: dari sensor sampai warning tampil.
  Duration get endToEndLatency =>
      warningDisplayedAt.difference(triggerMetricTimestamp);

  /// Apakah sampel valid untuk dimasukkan ke statistik.
  ///
  /// Sampel dianggap invalid jika:
  ///   - [triggerMetricTimestamp] di masa depan (clock skew).
  ///   - [endToEndLatency] negatif.
  bool get isValid =>
      !triggerMetricTimestamp.isAfter(warningDisplayedAt) &&
      !endToEndLatency.isNegative;

  /// Label kategori gabungan yang siap ditampilkan di UI.
  String get categoriesLabel {
    if (warningCategories.isEmpty) return 'Tanpa kategori jantung';
    return warningCategories.map(categoryLabel).join(' + ');
  }

  Map<String, dynamic> toJson() => {
        'id': id.toIso8601String(),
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

  @override
  List<Object?> get props => [
        id,
        triggerMetricTimestamp,
        triggerMetricType,
        triggerMetricValue,
        fetchCompletedAt,
        warningDisplayedAt,
        warningLevel,
        warningCategories,
        reasonsCount,
      ];

  /// Helper untuk menemukan metrik pemicu dari daftar metrik.
  ///
  /// Memilih metrik terbaru dari jenis yang berpotensi memicu warning
  /// (heart rate / SpO2 / body temperature).
  static HealthMetricEntity? pickTriggerMetric(
    List<HealthMetricEntity> metrics,
  ) {
    const triggerTypes = {
      HealthMetricType.heartRate,
      HealthMetricType.oxygenSaturation,
      HealthMetricType.bodyTemperature,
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
