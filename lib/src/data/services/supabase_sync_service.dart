import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/arrhythmia_warning_entity.dart';
import '../../domain/entities/health_metric_entity.dart';
import '../../domain/entities/health_sensor_diagnostic_entity.dart';

/// Service yang bertanggung jawab mengunggah semua data kesehatan ke Supabase.
///
/// Dipanggil dari [HealthSyncBloc] setelah fetch dari device berhasil.
/// Semua operasi bersifat fire-and-forget — kegagalan upload tidak
/// mengganggu tampilan data lokal.
class SupabaseSyncService {
  SupabaseSyncService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  // ─── Public API ────────────────────────────────────────────────────────────

  /// Upload metrik kesehatan ke tabel `health_metrics`.
  ///
  /// Menggunakan `upsert` dengan `onConflict` pada constraint dedup
  /// sehingga data duplikat diabaikan secara otomatis di level DB.
  Future<void> uploadMetrics(List<HealthMetricEntity> metrics) async {
    if (metrics.isEmpty) return;

    final userId = _currentUserId;
    if (userId == null) return;

    final platform = Platform.isAndroid ? 'android' : 'ios';

    final rows = metrics.map((m) => _metricToRow(m, userId, platform)).toList();

    // Batch upsert — conflict pada unique constraint (user_id, type, timestamp, source, value)
    await _client.from('health_metrics').upsert(
      rows,
      onConflict: 'user_id,type,timestamp,source,value',
      ignoreDuplicates: true,
    );
  }

  /// Buat record sesi sinkronisasi dan kembalikan ID-nya.
  Future<String?> startSyncSession({required int lookbackHours}) async {
    final userId = _currentUserId;
    if (userId == null) return null;

    final platform = Platform.isAndroid ? 'android' : 'ios';

    final response =
        await _client
            .from('sync_sessions')
            .insert({
              'user_id': userId,
              'platform': platform,
              'lookback_hours': lookbackHours,
              'status': 'in_progress',
            })
            .select('id')
            .single();

    return response['id'] as String?;
  }

  /// Tandai sesi sinkronisasi sebagai selesai.
  Future<void> completeSyncSession({
    required String sessionId,
    required int metricsCount,
  }) async {
    await _client
        .from('sync_sessions')
        .update({
          'status': 'success',
          'completed_at': DateTime.now().toIso8601String(),
          'metrics_count': metricsCount,
        })
        .eq('id', sessionId);
  }

  /// Tandai sesi sinkronisasi sebagai gagal.
  Future<void> failSyncSession({
    required String sessionId,
    required String errorMessage,
  }) async {
    await _client
        .from('sync_sessions')
        .update({
          'status': 'failed',
          'completed_at': DateTime.now().toIso8601String(),
          'error_message': errorMessage,
        })
        .eq('id', sessionId);
  }

  /// Upload hasil assessment aritmia ke tabel `arrhythmia_warnings`.
  /// Hanya menyimpan jika ada alert aktif (level != none).
  Future<void> uploadArrhythmiaWarning(
    ArrhythmiaWarningEntity warning,
  ) async {
    if (!warning.hasAlert) return;

    final userId = _currentUserId;
    if (userId == null) return;

    await _client.from('arrhythmia_warnings').insert({
      'user_id': userId,
      'level': warning.level.name,
      'title': warning.title,
      'message': warning.message,
      'reasons': warning.reasons,
      'assessed_at':
          (warning.assessedAt ?? DateTime.now()).toIso8601String(),
    });
  }

  /// Upload diagnostics sensor ke tabel `sensor_diagnostics`.
  Future<void> uploadDiagnostics({
    required List<HealthSensorDiagnosticEntity> diagnostics,
    String? syncSessionId,
  }) async {
    if (diagnostics.isEmpty) return;

    final userId = _currentUserId;
    if (userId == null) return;

    final rows = diagnostics
        .map(
          (d) => {
            'user_id': userId,
            'sync_session_id': syncSessionId,
            'metric_type': _metricTypeToString(d.type),
            'permission_granted': d.permissionGranted,
            'rows_24h': d.rows24h,
            'rows_fallback': d.rowsFallback,
          },
        )
        .toList();

    await _client.from('sensor_diagnostics').insert(rows);
  }

  // ─── Helpers ───────────────────────────────────────────────────────────────

  String? get _currentUserId => _client.auth.currentUser?.id;

  Map<String, Object?> _metricToRow(
    HealthMetricEntity metric,
    String userId,
    String platform,
  ) {
    return {
      'user_id': userId,
      'type': _metricTypeToString(metric.type),
      'value': metric.value,
      'timestamp': metric.timestamp.toIso8601String(),
      'source': metric.source,
      'platform': platform,
    };
  }

  String _metricTypeToString(HealthMetricType type) {
    return switch (type) {
      HealthMetricType.activeCalories => 'active_calories',
      HealthMetricType.bloodPressure => 'blood_pressure',
      HealthMetricType.bodyTemperature => 'body_temperature',
      HealthMetricType.distance => 'distance',
      HealthMetricType.heartRate => 'heart_rate',
      HealthMetricType.oxygenSaturation => 'oxygen_saturation',
      HealthMetricType.sleep => 'sleep',
      HealthMetricType.steps => 'steps',
    };
  }
}
