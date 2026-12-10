import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/arrhythmia_warning_entity.dart';
import '../../domain/entities/health_metric_entity.dart';
import '../../domain/entities/health_sensor_diagnostic_entity.dart';

/// Service untuk mengirim data kesehatan ke Supabase.
/// Sesuai schema: health_metrics, arrhythmia_warnings, sensor_diagnostics, sync_sessions.
class SupabaseSyncService {
  SupabaseSyncService._();

  static final SupabaseSyncService instance = SupabaseSyncService._();

  SupabaseClient get _client => Supabase.instance.client;

  bool get isLoggedIn => _client.auth.currentUser != null;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) throw Exception('User belum login ke Supabase.');
    return user.id;
  }

  /// Login anonymous — cocok untuk penelitian tanpa akun.
  Future<void> loginAnonymously() async {
    if (isLoggedIn) return;
    try {
      await _client.auth.signInAnonymously();
      debugPrint('[SupabaseSync] Login anonymous berhasil: $_userId');
    } catch (error) {
      debugPrint('[SupabaseSync] Login anonymous gagal: $error');
      rethrow;
    }
  }

  /// Upload full sync session: metrics + warning + diagnostics dalam satu alur.
  Future<void> uploadSyncSession({
    required List<HealthMetricEntity> metrics,
    required ArrhythmiaWarningEntity warning,
    required List<HealthSensorDiagnosticEntity> diagnostics,
    required Duration lookback,
  }) async {
    if (metrics.isEmpty) {
      debugPrint('[SupabaseSync] Tidak ada metrics untuk diupload');
      return;
    }

    try {
      final userId = _userId;
      final platform = Platform.isAndroid ? 'android' : 'ios';

      // 1. Buat sync session
      final sessionResponse = await _client
          .from('sync_sessions')
          .insert({
            'user_id': userId,
            'status': 'in_progress',
            'platform': platform,
            'lookback_hours': lookback.inHours,
          })
          .select('id')
          .single();

      final sessionId = sessionResponse['id'] as String;

      // 2. Upload metrics — upsert untuk menghindari duplikat (dedup constraint)
      final metricsRows = metrics.map((metric) => {
        'user_id': userId,
        'type': metric.type.name,
        'value': metric.value,
        'timestamp': metric.timestamp.toUtc().toIso8601String(),
        'source': metric.source,
        'platform': platform,
      }).toList();

      await _client.from('health_metrics').upsert(
        metricsRows,
        onConflict: 'user_id,type,timestamp,source,value',
      );

      // 3. Upload warning jika ada
      if (warning.hasAlert && warning.assessedAt != null) {
        await _client.from('arrhythmia_warnings').insert({
          'user_id': userId,
          'level': warning.level.name,
          'title': warning.title,
          'message': warning.message,
          'reasons': warning.reasons,
          'assessed_at': warning.assessedAt!.toUtc().toIso8601String(),
        });
      }

      // 4. Upload sensor diagnostics
      if (diagnostics.isNotEmpty) {
        final diagnosticsRows = diagnostics.map((diag) => {
          'user_id': userId,
          'sync_session_id': sessionId,
          'metric_type': diag.type.name,
          'permission_granted': diag.permissionGranted,
          'rows_24h': diag.rows24h,
          'rows_fallback': diag.rowsFallback,
        }).toList();

        await _client.from('sensor_diagnostics').insert(diagnosticsRows);
      }

      // 5. Tandai session selesai
      await _client.from('sync_sessions').update({
        'completed_at': DateTime.now().toUtc().toIso8601String(),
        'status': 'completed',
        'metrics_count': metrics.length,
      }).eq('id', sessionId);

      debugPrint(
        '[SupabaseSync] Upload selesai — '
        '${metrics.length} metrics, '
        '${diagnostics.length} diagnostics, '
        'warning: ${warning.level.name}',
      );
    } catch (error) {
      debugPrint('[SupabaseSync] Gagal upload sync session: $error');
      // Tidak throw — data tetap tersimpan di local cache
    }
  }

  /// Test koneksi ke Supabase.
  Future<bool> testConnection() async {
    try {
      await _client.from('health_metrics').select('id').limit(1);
      debugPrint('[SupabaseSync] Koneksi ke Supabase OK');
      return true;
    } catch (error) {
      debugPrint('[SupabaseSync] Koneksi ke Supabase gagal: $error');
      return false;
    }
  }
}
