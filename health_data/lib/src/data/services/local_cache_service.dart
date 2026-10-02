import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/health_metric_entity.dart';
import '../../domain/entities/warning_latency_sample_entity.dart';

/// Service untuk menyimpan data kesehatan dan sampel latensi secara lokal
/// menggunakan SharedPreferences.
///
/// Tujuan:
///   - Menghindari loading ulang dari Health Connect setiap kali buka app.
///   - Menyimpan sampel uji latensi agar tidak hilang saat app ditutup.
///   - Notifikasi background tetap berjalan karena Workmanager independen,
///     tapi data yang ditampilkan di UI tetap tersedia tanpa fetch ulang.
class LocalCacheService {
  LocalCacheService._();

  static final LocalCacheService instance = LocalCacheService._();

  static const String _metricsKey = 'cached_health_metrics';
  static const String _latencySamplesKey = 'cached_latency_samples';
  static const String _lastSyncAtKey = 'cached_last_sync_at';

  // ─── Health Metrics Cache ──────────────────────────────────────────────────

  /// Simpan metrik kesehatan ke cache lokal.
  Future<void> saveMetrics(List<HealthMetricEntity> metrics) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonList = metrics.map(_metricToJson).toList(growable: false);
      await prefs.setString(_metricsKey, jsonEncode(jsonList));
      await prefs.setString(
        _lastSyncAtKey,
        DateTime.now().toIso8601String(),
      );
      debugPrint(
        '[LocalCacheService] ${metrics.length} metrik disimpan ke cache.',
      );
    } catch (e) {
      debugPrint('[LocalCacheService] Gagal simpan metrik: $e');
    }
  }

  /// Muat metrik kesehatan dari cache lokal.
  /// Mengembalikan list kosong jika tidak ada cache.
  Future<List<HealthMetricEntity>> loadMetrics() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_metricsKey);
      if (raw == null || raw.isEmpty) return const [];

      final jsonList = jsonDecode(raw) as List<dynamic>;
      final metrics = jsonList
          .map((j) => _metricFromJson(j as Map<String, dynamic>))
          .whereType<HealthMetricEntity>()
          .toList(growable: false);
      debugPrint(
        '[LocalCacheService] ${metrics.length} metrik dimuat dari cache.',
      );
      return metrics;
    } catch (e) {
      debugPrint('[LocalCacheService] Gagal muat metrik: $e');
      return const [];
    }
  }

  /// Waktu terakhir data disinkronkan (dari cache).
  Future<DateTime?> loadLastSyncAt() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_lastSyncAtKey);
      if (raw == null) return null;
      return DateTime.parse(raw);
    } catch (_) {
      return null;
    }
  }

  // ─── Latency Samples Cache ─────────────────────────────────────────────────

  /// Simpan sampel latensi ke cache lokal.
  Future<void> saveLatencySamples(
    List<WarningLatencySampleEntity> samples,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonList = samples.map((s) => s.toJson()).toList(growable: false);
      await prefs.setString(_latencySamplesKey, jsonEncode(jsonList));
      debugPrint(
        '[LocalCacheService] ${samples.length} sampel latensi disimpan.',
      );
    } catch (e) {
      debugPrint('[LocalCacheService] Gagal simpan sampel latensi: $e');
    }
  }

  /// Muat sampel latensi dari cache lokal.
  Future<List<WarningLatencySampleEntity>> loadLatencySamples() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_latencySamplesKey);
      if (raw == null || raw.isEmpty) return const [];

      final jsonList = jsonDecode(raw) as List<dynamic>;
      final samples = jsonList
          .map((j) => WarningLatencySampleEntity.fromJson(
                j as Map<String, dynamic>,
              ))
          .toList(growable: false);
      debugPrint(
        '[LocalCacheService] ${samples.length} sampel latensi dimuat.',
      );
      return samples;
    } catch (e) {
      debugPrint('[LocalCacheService] Gagal muat sampel latensi: $e');
      return const [];
    }
  }

  /// Hapus semua cache (untuk logout atau reset).
  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_metricsKey);
    await prefs.remove(_latencySamplesKey);
    await prefs.remove(_lastSyncAtKey);
    debugPrint('[LocalCacheService] Cache dihapus.');
  }

  // ─── Serialisasi HealthMetricEntity ────────────────────────────────────────

  Map<String, dynamic> _metricToJson(HealthMetricEntity metric) => {
        'value': metric.value,
        'timestamp': metric.timestamp.toIso8601String(),
        'type': metric.type.name,
        'source': metric.source,
      };

  HealthMetricEntity? _metricFromJson(Map<String, dynamic> json) {
    try {
      return HealthMetricEntity(
        value: (json['value'] as num).toDouble(),
        timestamp: DateTime.parse(json['timestamp'] as String),
        type: HealthMetricType.values.firstWhere(
          (e) => e.name == json['type'],
        ),
        source: json['source'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}
