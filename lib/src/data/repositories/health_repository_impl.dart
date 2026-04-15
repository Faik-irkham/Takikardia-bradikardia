import 'dart:isolate';
import 'dart:io';

import 'package:health/health.dart';

import '../../core/error/health_failures.dart';
import '../../domain/entities/health_metric_entity.dart';
import '../../domain/repositories/i_health_repository.dart';
import '../models/health_metric_model.dart';

class HealthRepositoryImpl implements IHealthRepository {
  HealthRepositoryImpl({Health? health}) : _health = health ?? Health();

  final Health _health;
  bool _isConfigured = false;

  static const List<HealthDataType> _trackedTypes = [
    HealthDataType.HEART_RATE,
    HealthDataType.STEPS,
  ];

  @override
  Future<List<HealthMetricEntity>> fetchLast24HoursMetrics({
    DateTime? endTime,
    Duration lookback = const Duration(hours: 24),
  }) async {
    await _ensureConfigured();

    final now = endTime ?? DateTime.now();
    final from = now.subtract(lookback);

    await _requestPermissions();

    try {
      final points = await _health.getHealthDataFromTypes(
        startTime: from,
        endTime: now,
        types: _trackedTypes,
      );

      final List<Map<String, Object?>> rawEntries = points
          .map((point) => _pointToPrimitiveMap(point))
          .whereType<Map<String, Object?>>()
          .toList(growable: false);

      final normalizedMaps = await Isolate.run<List<Map<String, Object?>>>(() {
        return _normalizeAndDeduplicate(rawEntries);
      });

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
  Future<void> promptInstallHealthConnect() async {
    await _ensureConfigured();

    if (!Platform.isAndroid) {
      return;
    }

    try {
      await _health.installHealthConnect();
    } catch (error) {
      throw DataFetchFailure('Gagal membuka installer Health Connect: $error');
    }
  }

  Future<void> _requestPermissions() async {
    try {
      if (Platform.isAndroid) {
        final status = await _health.getHealthConnectSdkStatus();

        if (status != HealthConnectSdkStatus.sdkAvailable) {
          final message = switch (status) {
            HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired =>
              'Google Health Connect sudah terdeteksi, tetapi perlu update dari Play Store. Silakan update Health Connect lalu ulangi sinkronisasi.',
            HealthConnectSdkStatus.sdkUnavailable =>
              'Google Health Connect belum tersedia/aktif untuk perangkat ini. Jika aplikasinya sudah terpasang, pastikan versi terbaru dan coba buka sekali aplikasi Health Connect-nya.',
            null =>
              'Status Google Health Connect tidak dapat dibaca. Pastikan Health Connect terpasang dan aktif, lalu coba lagi.',
            _ => 'Google Health Connect belum siap digunakan di perangkat ini.',
          };
          throw HealthConnectUnavailableFailure(message);
        }
      }

      final permissions = List<HealthDataAccess>.filled(
        _trackedTypes.length,
        HealthDataAccess.READ,
      );

      final granted = await _health.requestAuthorization(
        _trackedTypes,
        permissions: permissions,
      );

      if (!granted) {
        throw const PermissionDeniedFailure(
          'Akses data kesehatan ditolak oleh pengguna atau sistem.',
        );
      }
    } catch (error) {
      if (error is HealthFailure) {
        rethrow;
      }
      throw PermissionDeniedFailure(
        'Gagal meminta permission health data: $error',
      );
    }
  }

  Future<void> _ensureConfigured() async {
    if (_isConfigured) {
      return;
    }
    await _health.configure();
    _isConfigured = true;
  }

  Map<String, Object?>? _pointToPrimitiveMap(HealthDataPoint point) {
    final metricType = _mapMetricType(point.type);
    if (metricType == null) {
      return null;
    }

    final value = _toDoubleValue(point.value);
    if (value == null) {
      return null;
    }

    final dynamic sourcePoint = point;
    final source = (sourcePoint.sourceName ?? sourcePoint.sourceId ?? 'unknown')
        .toString();

    return {
      'value': value,
      'timestamp': point.dateFrom.millisecondsSinceEpoch,
      'type': switch (metricType) {
        HealthMetricType.heartRate => 'heart_rate',
        HealthMetricType.steps => 'steps',
      },
      'source': source,
    };
  }

  HealthMetricType? _mapMetricType(HealthDataType type) {
    return switch (type) {
      HealthDataType.HEART_RATE => HealthMetricType.heartRate,
      HealthDataType.STEPS => HealthMetricType.steps,
      _ => null,
    };
  }

  static List<Map<String, Object?>> _normalizeAndDeduplicate(
    List<Map<String, Object?>> rows,
  ) {
    try {
      final dedup = <String, Map<String, Object?>>{};
      for (final row in rows) {
        final key =
            '${row['type']}|${row['timestamp']}|${row['source']}|${row['value']}';
        dedup[key] = row;
      }

      final result = dedup.values.toList(growable: false)
        ..sort(
          (a, b) => (a['timestamp'] as int).compareTo(b['timestamp'] as int),
        );

      return result;
    } catch (error) {
      throw DataNormalizationFailure('Gagal menormalisasi data: $error');
    }
  }

  double? _toDoubleValue(dynamic value) {
    if (value is num) {
      return value.toDouble();
    }

    final dynamic dynamicValue = value;

    if (dynamicValue.numericValue is num) {
      return (dynamicValue.numericValue as num).toDouble();
    }

    if (dynamicValue.value is num) {
      return (dynamicValue.value as num).toDouble();
    }

    final parsed = double.tryParse(dynamicValue.toString());
    if (parsed != null) {
      return parsed;
    }

    return null;
  }
}
