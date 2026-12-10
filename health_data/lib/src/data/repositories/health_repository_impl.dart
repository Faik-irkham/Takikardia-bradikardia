import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:health/health.dart';

import '../../core/error/health_failures.dart';
import '../../domain/entities/health_metric_entity.dart';
import '../../domain/entities/health_sensor_diagnostic_entity.dart';
import '../../domain/repositories/i_health_repository.dart';
import '../models/health_metric_model.dart';
import 'constants/health_fetch_constants.dart';
import 'helpers/health_data_fetcher.dart';
import 'helpers/health_data_mapper.dart';
import 'helpers/health_data_normalizer.dart';
import 'helpers/health_permission_manager.dart';

class HealthRepositoryImpl implements IHealthRepository {
  HealthRepositoryImpl({Health? health}) : _health = health ?? Health() {
    _permissionManager = HealthPermissionManager(_health);
    _dataFetcher = HealthDataFetcher(_health);
  }

  final Health _health;
  late final HealthPermissionManager _permissionManager;
  late final HealthDataFetcher _dataFetcher;

  bool _isConfigured = false;
  List<HealthSensorDiagnosticEntity> _lastDiagnostics = const [];

  DateTime? _lastSuccessfulFetchTime;
  DateTime? _lastFetchAttemptTime;

  @override
  Future<List<HealthMetricEntity>> fetchLast24HoursMetrics({
    DateTime? endTime,
    Duration lookback = const Duration(days: 7),
  }) async {
    await _ensureConfigured();

    final now = endTime ?? DateTime.now();
    final isBackgroundRefresh =
        lookback <= HealthFetchConstants.backgroundRefreshThreshold;

    // Throttling — skip jika fetch terlalu cepat
    if (isBackgroundRefresh && _lastFetchAttemptTime != null) {
      final timeSinceLastAttempt = now.difference(_lastFetchAttemptTime!);
      if (timeSinceLastAttempt < HealthFetchConstants.minFetchInterval) {
        debugPrint(
          '[HealthRepo] Skip fetch: terlalu cepat (${timeSinceLastAttempt.inSeconds}s)',
        );
        return const [];
      }
    }

    _lastFetchAttemptTime = now;

    final from = isBackgroundRefresh && _lastSuccessfulFetchTime != null
        ? _lastSuccessfulFetchTime!
        : now.subtract(lookback);

    debugPrint(
      '[HealthRepo] ${isBackgroundRefresh ? 'Background refresh' : 'Full fetch'}: $from → $now',
    );

    final grantedTypes = await _permissionManager.requestPermissions();

    final permissionByMetric = {
      for (final t in HealthMetricType.values) t: false,
    };
    final rows24hByMetric = {
      for (final t in HealthMetricType.values) t: 0,
    };
    final rowsFallbackByMetric = {
      for (final t in HealthMetricType.values) t: 0,
    };

    for (final type in grantedTypes) {
      final metricType = HealthDataMapper.toMetricType(type);
      if (metricType != null) permissionByMetric[metricType] = true;
    }

    if (grantedTypes.isEmpty) {
      _lastDiagnostics = _buildDiagnostics(
        permissionByMetric: permissionByMetric,
        rows24hByMetric: rows24hByMetric,
        rowsFallbackByMetric: rowsFallbackByMetric,
      );
      throw const PermissionDeniedFailure(
        'Tidak ada permission health data yang disetujui. '
        'Silakan izinkan minimal satu sensor di Health Connect.',
      );
    }

    try {
      final hasHistoryAccess = Platform.isAndroid
          ? await _permissionManager.ensureHealthDataHistoryAccess()
          : false;

      final points = await _dataFetcher.fetchHealthData(
        from: from,
        to: now,
        grantedTypes: grantedTypes,
        isBackgroundRefresh: isBackgroundRefresh,
        hasHistoryAccess: hasHistoryAccess,
        rows24hByMetric: rows24hByMetric,
        rowsFallbackByMetric: rowsFallbackByMetric,
      );

      debugPrint('[HealthRepo] Total data points: ${points.length}');
      _dataFetcher.logSourceCoverage(points);

      _lastDiagnostics = _buildDiagnostics(
        permissionByMetric: permissionByMetric,
        rows24hByMetric: rows24hByMetric,
        rowsFallbackByMetric: rowsFallbackByMetric,
      );

      final rawEntries = points
          .map(HealthDataMapper.pointToPrimitiveMap)
          .whereType<Map<String, Object?>>()
          .toList(growable: false);

      final normalizedMaps = await Isolate.run<List<Map<String, Object?>>>(
        () => HealthDataNormalizer.normalizeAndDeduplicate(rawEntries),
      );

      debugPrint(
        '[HealthRepo] Total setelah dedup: ${normalizedMaps.length}',
      );

      final hasNewData = isBackgroundRefresh
          ? normalizedMaps.isNotEmpty
          : true;

      if (hasNewData) {
        _lastSuccessfulFetchTime = now;
      }

      return normalizedMaps
          .map(HealthMetricModel.fromNormalizedMap)
          .toList(growable: false);
    } on HealthFailure {
      rethrow;
    } catch (error) {
      throw DataFetchFailure('Gagal menarik data kesehatan: $error');
    }
  }

  @override
  Future<List<HealthSensorDiagnosticEntity>> getLastDiagnostics() async {
    return _lastDiagnostics;
  }

  @override
  Future<void> promptInstallHealthConnect() async {
    await _ensureConfigured();

    if (!Platform.isAndroid) return;

    try {
      await _health.installHealthConnect();
    } catch (error) {
      throw DataFetchFailure('Gagal membuka installer Health Connect: $error');
    }
  }

  Future<void> _ensureConfigured() async {
    if (_isConfigured) return;
    await _health.configure();
    _isConfigured = true;
  }

  List<HealthSensorDiagnosticEntity> _buildDiagnostics({
    required Map<HealthMetricType, bool> permissionByMetric,
    required Map<HealthMetricType, int> rows24hByMetric,
    required Map<HealthMetricType, int> rowsFallbackByMetric,
  }) {
    final diagnostics = HealthMetricType.values
        .map(
          (type) => HealthSensorDiagnosticEntity(
            type: type,
            permissionGranted: permissionByMetric[type] ?? false,
            rows24h: rows24hByMetric[type] ?? 0,
            rowsFallback: rowsFallbackByMetric[type] ?? 0,
          ),
        )
        .toList(growable: false);

    debugPrint('[HealthRepo] ═══ Diagnostics Summary ═══');
    for (final d in diagnostics) {
      final status = d.permissionGranted ? '✓' : '✗';
      debugPrint(
        '[HealthRepo] $status ${d.type.name}: 24h=${d.rows24h}, fallback=${d.rowsFallback}',
      );
    }

    return diagnostics;
  }
}
