import 'package:flutter/foundation.dart';
import 'package:health/health.dart';

import '../../../domain/entities/health_metric_entity.dart';
import '../constants/health_fetch_constants.dart';
import 'health_data_mapper.dart';

class HealthDataFetcher {
  HealthDataFetcher(this._health);

  final Health _health;

  /// Fetch health data dengan fallback untuk sparse metrics.
  Future<List<HealthDataPoint>> fetchHealthData({
    required DateTime from,
    required DateTime to,
    required List<HealthDataType> grantedTypes,
    required bool isBackgroundRefresh,
    required bool hasHistoryAccess,
    required Map<HealthMetricType, int> rows24hByMetric,
    required Map<HealthMetricType, int> rowsFallbackByMetric,
  }) async {
    final points = <HealthDataPoint>[];

    // Batch fetch semua tipe sekaligus
    try {
      debugPrint('[DataFetcher] → Batch fetch ${grantedTypes.length} tipe...');
      final batchPoints = await _health.getHealthDataFromTypes(
        startTime: from,
        endTime: to,
        types: grantedTypes,
      );
      points.addAll(batchPoints);
      debugPrint('[DataFetcher] Batch fetch: ${batchPoints.length} rows');

      _updateRowCounts(batchPoints, rows24hByMetric);
    } catch (error) {
      debugPrint('[DataFetcher] ✗ Batch fetch gagal: $error');
    }

    // Fallback untuk sparse metrics jika tidak ada data (hanya untuk full fetch)
    if (!isBackgroundRefresh) {
      await _fetchSparseFallback(
        now: to,
        grantedTypes: grantedTypes,
        rows24hByMetric: rows24hByMetric,
        rowsFallbackByMetric: rowsFallbackByMetric,
        hasHistoryAccess: hasHistoryAccess,
        points: points,
      );
    }

    return points;
  }

  Future<void> _fetchSparseFallback({
    required DateTime now,
    required List<HealthDataType> grantedTypes,
    required Map<HealthMetricType, int> rows24hByMetric,
    required Map<HealthMetricType, int> rowsFallbackByMetric,
    required bool hasHistoryAccess,
    required List<HealthDataPoint> points,
  }) async {
    final sparseTypes = grantedTypes
        .where(HealthDataMapper.isSparseMetricType)
        .toList(growable: false);

    final sparseWithNoData = sparseTypes.where((type) {
      final metricType = HealthDataMapper.toMetricType(type);
      return metricType != null && (rows24hByMetric[metricType] ?? 0) == 0;
    }).toList(growable: false);

    if (sparseWithNoData.isEmpty) return;

    // 30-day fallback
    debugPrint(
      '[DataFetcher] Fallback 30d untuk ${sparseWithNoData.length} sparse types',
    );
    try {
      final fallbackFrom = now.subtract(HealthFetchConstants.sparseMetricsFallbackLookback);
      final fallbackPoints = await _health.getHealthDataFromTypes(
        startTime: fallbackFrom,
        endTime: now,
        types: sparseWithNoData,
      );
      points.addAll(fallbackPoints);
      debugPrint('[DataFetcher] Fallback 30d: ${fallbackPoints.length} rows');

      _updateRowCounts(fallbackPoints, rowsFallbackByMetric);

      // Extended fallback (3 years) jika masih kosong dan history access granted
      if (fallbackPoints.isEmpty && hasHistoryAccess) {
        await _fetchExtendedFallback(
          now: now,
          sparseWithNoData: sparseWithNoData,
          rowsFallbackByMetric: rowsFallbackByMetric,
          points: points,
        );
      }
    } catch (error) {
      debugPrint('[DataFetcher] ✗ Fallback 30d gagal: $error');
    }
  }

  Future<void> _fetchExtendedFallback({
    required DateTime now,
    required List<HealthDataType> sparseWithNoData,
    required Map<HealthMetricType, int> rowsFallbackByMetric,
    required List<HealthDataPoint> points,
  }) async {
    final stillEmpty = sparseWithNoData.where((type) {
      final metricType = HealthDataMapper.toMetricType(type);
      return metricType != null && (rowsFallbackByMetric[metricType] ?? 0) == 0;
    }).toList(growable: false);

    if (stillEmpty.isEmpty) return;

    debugPrint('[DataFetcher] Fallback 3y untuk ${stillEmpty.length} tipe');
    try {
      final maxFrom = now.subtract(HealthFetchConstants.sparseMetricsMaxLookback);
      final extendedPoints = await _health.getHealthDataFromTypes(
        startTime: maxFrom,
        endTime: now,
        types: stillEmpty,
      );
      points.addAll(extendedPoints);
      debugPrint('[DataFetcher] Fallback 3y: ${extendedPoints.length} rows');

      _updateRowCounts(extendedPoints, rowsFallbackByMetric);
    } catch (error) {
      debugPrint('[DataFetcher] ✗ Fallback 3y gagal: $error');
    }
  }

  void _updateRowCounts(
    List<HealthDataPoint> points,
    Map<HealthMetricType, int> rowsByMetric,
  ) {
    for (final point in points) {
      final metricType = HealthDataMapper.toMetricType(point.type);
      if (metricType != null) {
        rowsByMetric[metricType] = (rowsByMetric[metricType] ?? 0) + 1;
      }
    }
  }

  /// Log source coverage untuk debugging
  void logSourceCoverage(List<HealthDataPoint> points) {
    if (points.isEmpty) {
      debugPrint('[DataFetcher] Ringkasan source: tidak ada data point');
      return;
    }

    final countsBySourceAndType = <String, int>{};
    for (final point in points) {
      final sourcePoint = point as dynamic;
      final source = (sourcePoint.sourceName ?? sourcePoint.sourceId ?? 'unknown').toString();
      final key = '$source|${point.type.name}';
      countsBySourceAndType[key] = (countsBySourceAndType[key] ?? 0) + 1;
    }

    final sortedKeys = countsBySourceAndType.keys.toList(growable: false)..sort();

    debugPrint('[DataFetcher] Ringkasan source x type:');
    for (final key in sortedKeys) {
      final separator = key.indexOf('|');
      final source = separator >= 0 ? key.substring(0, separator) : key;
      final typeName = separator >= 0 ? key.substring(separator + 1) : 'unknown';
      final count = countsBySourceAndType[key] ?? 0;
      debugPrint('[DataFetcher] source=$source, type=$typeName, rows=$count');
    }
  }
}
