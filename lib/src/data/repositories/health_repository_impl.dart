import 'dart:isolate';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:health/health.dart';

import '../../core/error/health_failures.dart';
import '../../domain/entities/health_metric_entity.dart';
import '../../domain/entities/health_sensor_diagnostic_entity.dart';
import '../../domain/repositories/i_health_repository.dart';
import '../models/health_metric_model.dart';

class HealthRepositoryImpl implements IHealthRepository {
  HealthRepositoryImpl({Health? health}) : _health = health ?? Health();

  static const MethodChannel _fitCloudBridgeChannel = MethodChannel(
    'com.example.health_data/fitcloud_bridge',
  );

  final Health _health;
  bool _isConfigured = false;
  bool _historyAccessChecked = false;
  bool _hasHealthDataHistoryAccess = false;
  List<HealthSensorDiagnosticEntity> _lastDiagnostics = const [];

  static const Set<HealthMetricType> _nativeFallbackMetrics = {
    HealthMetricType.bloodPressure,
    HealthMetricType.bodyTemperature,
    HealthMetricType.oxygenSaturation,
    HealthMetricType.distance,
    HealthMetricType.heartRate,
    HealthMetricType.sleep,
    HealthMetricType.steps,
  };

  static const Set<HealthMetricType> _nativePrioritySparseMetrics = {
    HealthMetricType.bodyTemperature,
    HealthMetricType.oxygenSaturation,
    HealthMetricType.sleep,
  };

  static const List<HealthDataType> _fetchTypesAndroid = [
    HealthDataType.ACTIVE_ENERGY_BURNED,
    HealthDataType.BLOOD_PRESSURE_SYSTOLIC,
    HealthDataType.BLOOD_PRESSURE_DIASTOLIC,
    HealthDataType.BODY_TEMPERATURE,
    HealthDataType.SKIN_TEMPERATURE,
    HealthDataType.DISTANCE_DELTA,
    HealthDataType.HEART_RATE,
    HealthDataType.RESTING_HEART_RATE,
    HealthDataType.BLOOD_OXYGEN,
    HealthDataType.SLEEP_ASLEEP,
    HealthDataType.SLEEP_AWAKE,
    HealthDataType.SLEEP_AWAKE_IN_BED,
    HealthDataType.SLEEP_DEEP,
    HealthDataType.SLEEP_OUT_OF_BED,
    HealthDataType.SLEEP_LIGHT,
    HealthDataType.SLEEP_REM,
    HealthDataType.SLEEP_SESSION,
    HealthDataType.SLEEP_UNKNOWN,
    HealthDataType.STEPS,
  ];

  static const List<HealthDataType> _fetchTypesIos = [
    HealthDataType.ACTIVE_ENERGY_BURNED,
    HealthDataType.BLOOD_PRESSURE_SYSTOLIC,
    HealthDataType.BLOOD_PRESSURE_DIASTOLIC,
    HealthDataType.BODY_TEMPERATURE,
    HealthDataType.DISTANCE_WALKING_RUNNING,
    HealthDataType.HEART_RATE,
    HealthDataType.RESTING_HEART_RATE,
    HealthDataType.BLOOD_OXYGEN,
    HealthDataType.SLEEP_ASLEEP,
    HealthDataType.SLEEP_AWAKE,
    HealthDataType.SLEEP_AWAKE_IN_BED,
    HealthDataType.SLEEP_DEEP,
    HealthDataType.SLEEP_IN_BED,
    HealthDataType.SLEEP_OUT_OF_BED,
    HealthDataType.SLEEP_LIGHT,
    HealthDataType.SLEEP_REM,
    HealthDataType.SLEEP_SESSION,
    HealthDataType.SLEEP_UNKNOWN,
    HealthDataType.STEPS,
  ];

  // Request one permission per target sensor category to avoid repeated prompts.
  static const List<HealthDataType> _permissionTypesAndroid = [
    HealthDataType.ACTIVE_ENERGY_BURNED,
    HealthDataType.BLOOD_PRESSURE_SYSTOLIC,
    HealthDataType.BODY_TEMPERATURE,
    HealthDataType.DISTANCE_DELTA,
    HealthDataType.HEART_RATE,
    HealthDataType.BLOOD_OXYGEN,
    HealthDataType.SLEEP_SESSION,
    HealthDataType.STEPS,
  ];

  static const List<HealthDataType> _permissionTypesIos = [
    HealthDataType.ACTIVE_ENERGY_BURNED,
    HealthDataType.BLOOD_PRESSURE_SYSTOLIC,
    HealthDataType.BODY_TEMPERATURE,
    HealthDataType.DISTANCE_WALKING_RUNNING,
    HealthDataType.HEART_RATE,
    HealthDataType.BLOOD_OXYGEN,
    HealthDataType.SLEEP_SESSION,
    HealthDataType.STEPS,
  ];

  static const Duration _sparseMetricsFallbackLookback = Duration(days: 30);
  static const Duration _sparseMetricsExtendedLookback = Duration(days: 180);
  static const Duration _sparseMetricsMaxLookback = Duration(days: 365 * 3);
  static const Duration _nativeRealtimeThreshold = Duration(minutes: 15);
  static const Duration _nativeRealtimeSparseLookback = Duration(hours: 6);

  @override
  Future<List<HealthMetricEntity>> fetchLast24HoursMetrics({
    DateTime? endTime,
    Duration lookback = const Duration(hours: 24),
  }) async {
    await _ensureConfigured();

    final now = endTime ?? DateTime.now();
    final from = now.subtract(lookback);
    final isNativeRealtimeRequest =
        Platform.isAndroid && lookback <= _nativeRealtimeThreshold;

    final grantedTypes = await _requestPermissions();
    final permissionByMetric = {
      for (final metricType in HealthMetricType.values) metricType: false,
    };
    final rows24hByMetric = {
      for (final metricType in HealthMetricType.values) metricType: 0,
    };
    final rowsFallbackByMetric = {
      for (final metricType in HealthMetricType.values) metricType: 0,
    };

    for (final type in grantedTypes) {
      final metricType = _mapMetricType(type);
      if (metricType != null) {
        permissionByMetric[metricType] = true;
      }
    }

    final hasHealthPermissions = grantedTypes.isNotEmpty;

    if (!hasHealthPermissions && !Platform.isAndroid) {
      _lastDiagnostics = _buildDiagnostics(
        permissionByMetric: permissionByMetric,
        rows24hByMetric: rows24hByMetric,
        rowsFallbackByMetric: rowsFallbackByMetric,
      );
      throw const PermissionDeniedFailure(
        'Tidak ada permission health data yang disetujui. Silakan izinkan minimal satu sensor (mis. Heart Rate atau Steps) di Health Connect.',
      );
    }

    if (!hasHealthPermissions && Platform.isAndroid) {
      debugPrint(
        '[HealthRepo] Permission Health Connect kosong, lanjutkan dengan fallback native FitCloud.',
      );
    }

    try {
      final points = <HealthDataPoint>[];
      final hasHistoryAccess = Platform.isAndroid
          ? await _ensureHealthDataHistoryAccess()
          : false;

      debugPrint(
        '[HealthRepo] Mulai fetch data kesehatan dari $from sampai $now',
      );
      if (Platform.isAndroid) {
        debugPrint(
          '[HealthRepo] History access status: ${hasHistoryAccess ? 'granted' : 'denied/not-required'}',
        );
      }
      debugPrint(
        '[HealthRepo] Permission granted untuk ${grantedTypes.length} tipe: ${grantedTypes.map((t) => t.name).join(", ")}',
      );

      for (final type in grantedTypes) {
        if (isNativeRealtimeRequest) {
          // Realtime mode uses direct native FitCloud snapshots instead of
          // waiting for Health Connect batch writes from third-party apps.
          continue;
        }

        try {
          final typedPoints24h = await _health.getHealthDataFromTypes(
            startTime: from,
            endTime: now,
            types: [type],
          );
          var typedPoints = typedPoints24h;
          var rowsFallback = 0;

          if (typedPoints.isEmpty && _isSparseMetricType(type)) {
            final fallbackFrom = now.subtract(_sparseMetricsFallbackLookback);
            typedPoints = await _health.getHealthDataFromTypes(
              startTime: fallbackFrom,
              endTime: now,
              types: [type],
            );
            rowsFallback = typedPoints.length;

            if (typedPoints.isEmpty && _needsLongHistoryLookup(type)) {
              if (Platform.isAndroid && !hasHistoryAccess) {
                debugPrint(
                  '[HealthRepo] ${type.name}: lewati fallback >30 hari karena history access belum granted',
                );
              }

              if (Platform.isAndroid && !hasHistoryAccess) {
                // Health Connect membatasi pembacaan data lama tanpa history access.
                debugPrint(
                  '[HealthRepo] ${type.name}: 0 rows (24h) → ${typedPoints.length} rows (30d fallback)',
                );
                final metricType = _mapMetricType(type);
                if (metricType != null) {
                  rows24hByMetric[metricType] =
                      (rows24hByMetric[metricType] ?? 0) +
                      typedPoints24h.length;
                  rowsFallbackByMetric[metricType] =
                      (rowsFallbackByMetric[metricType] ?? 0) + rowsFallback;
                }
                points.addAll(typedPoints);
                continue;
              }

              final extendedFrom = now.subtract(_sparseMetricsExtendedLookback);
              typedPoints = await _health.getHealthDataFromTypes(
                startTime: extendedFrom,
                endTime: now,
                types: [type],
              );
              rowsFallback = typedPoints.length;
              debugPrint(
                '[HealthRepo] ${type.name}: 0 rows (24h) → ${typedPoints.length} rows (180d fallback)',
              );

              if (typedPoints.isEmpty) {
                final maxFrom = now.subtract(_sparseMetricsMaxLookback);
                typedPoints = await _health.getHealthDataFromTypes(
                  startTime: maxFrom,
                  endTime: now,
                  types: [type],
                );
                rowsFallback = typedPoints.length;
                debugPrint(
                  '[HealthRepo] ${type.name}: 0 rows (180d) → ${typedPoints.length} rows (3y fallback)',
                );
              }
            } else {
              debugPrint(
                '[HealthRepo] ${type.name}: 0 rows (24h) → ${typedPoints.length} rows (30d fallback)',
              );
            }
          } else {
            debugPrint('[HealthRepo] ${type.name}: ${typedPoints.length} rows');
          }

          final metricType = _mapMetricType(type);
          if (metricType != null) {
            rows24hByMetric[metricType] =
                (rows24hByMetric[metricType] ?? 0) + typedPoints24h.length;
            rowsFallbackByMetric[metricType] =
                (rowsFallbackByMetric[metricType] ?? 0) + rowsFallback;
          }

          points.addAll(typedPoints);
        } catch (error) {
          debugPrint('[HealthRepo] ✗ Error fetch ${type.name}: $error');
        }
      }

      debugPrint('[HealthRepo] Total data points diambil: ${points.length}');
      _logSourceCoverage(points);

      final healthConnectRows = points
          .map((point) => _pointToPrimitiveMap(point))
          .whereType<Map<String, Object?>>()
          .toList(growable: false);

      final usableHealthConnectRowsByMetric = _countUsableRowsByMetric(
        healthConnectRows,
      );

      final nativeFallbackRows = await _fetchNativeFitCloudFallback(
        startTime: isNativeRealtimeRequest
            ? now.subtract(_nativeRealtimeSparseLookback)
            : now.subtract(_sparseMetricsMaxLookback),
        endTime: now,
        realtimeOnly: isNativeRealtimeRequest,
        permissionByMetric: permissionByMetric,
        usableHealthConnectRowsByMetric: usableHealthConnectRowsByMetric,
        rowsFallbackByMetric: rowsFallbackByMetric,
      );

      if (nativeFallbackRows.isNotEmpty) {
        debugPrint(
          '[HealthRepo] Native fallback FitCloud menambah ${nativeFallbackRows.length} rows',
        );
      }

      if (!hasHealthPermissions && nativeFallbackRows.isEmpty) {
        _lastDiagnostics = _buildDiagnostics(
          permissionByMetric: permissionByMetric,
          rows24hByMetric: rows24hByMetric,
          rowsFallbackByMetric: rowsFallbackByMetric,
        );
        throw const PermissionDeniedFailure(
          'Permission Health Connect belum diberikan dan fallback native FitCloud belum mengembalikan data.',
        );
      }

      _lastDiagnostics = _buildDiagnostics(
        permissionByMetric: permissionByMetric,
        rows24hByMetric: rows24hByMetric,
        rowsFallbackByMetric: rowsFallbackByMetric,
      );

      final List<Map<String, Object?>> rawEntries = [
        ...healthConnectRows,
        ...nativeFallbackRows,
      ];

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
  Future<List<HealthSensorDiagnosticEntity>> getLastDiagnostics() async {
    return _lastDiagnostics;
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

  Future<List<HealthDataType>> _requestPermissions() async {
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

        await _ensureHealthDataHistoryAccess();
      }

      final permissionTypes = _permissionTypesForCurrentPlatform();
      debugPrint(
        '[HealthRepo] Memulai request permission untuk ${permissionTypes.length} tipe data: ${permissionTypes.map((t) => t.name).join(", ")}',
      );

      final grantedTypes = <HealthDataType>{};
      final deniedTypes = <String>[];
      final errorTypes = <String, String>{};

      // Request per tipe untuk menghindari mismatch panjang types/permissions.
      for (final type in permissionTypes) {
        try {
          debugPrint('[HealthRepo] Meminta permission untuk: ${type.name}');
          final alreadyGranted = await _health.hasPermissions(
            [type],
            permissions: const [HealthDataAccess.READ],
          );

          if (alreadyGranted == true) {
            final expandedTypes = _expandFetchTypes(type);
            grantedTypes.addAll(expandedTypes);
            debugPrint(
              '[HealthRepo] ✓ Permission sudah aktif untuk ${type.name} → ${expandedTypes.map((t) => t.name).join(", ")}',
            );
            continue;
          }

          final requested = await _health.requestAuthorization(
            [type],
            permissions: const [HealthDataAccess.READ],
          );
          if (requested) {
            final expandedTypes = _expandFetchTypes(type);
            grantedTypes.addAll(expandedTypes);
            debugPrint(
              '[HealthRepo] ✓ Permission granted untuk ${type.name} → ${expandedTypes.map((t) => t.name).join(", ")}',
            );
          } else {
            deniedTypes.add(type.name);
            debugPrint('[HealthRepo] ✗ Permission denied untuk: ${type.name}');
          }
        } catch (error, stacktrace) {
          errorTypes[type.name] = error.toString();
          debugPrint(
            '[HealthRepo] ⚠ Error saat request ${type.name}: $error\n$stacktrace',
          );
        }
      }

      debugPrint('[HealthRepo] ═══ Ringkasan Permission ═══');
      debugPrint(
        '[HealthRepo] ✓ Di-grant: ${grantedTypes.isNotEmpty ? grantedTypes.map((t) => t.name).join(", ") : "TIDAK ADA"}',
      );
      if (deniedTypes.isNotEmpty) {
        debugPrint('[HealthRepo] ✗ Di-deny: ${deniedTypes.join(", ")}');
      }
      if (errorTypes.isNotEmpty) {
        for (final entry in errorTypes.entries) {
          debugPrint('[HealthRepo] ⚠ Error di ${entry.key}: ${entry.value}');
        }
      }

      if (grantedTypes.isEmpty) {
        debugPrint(
          '[HealthRepo] ❌ PERHATIAN: Tidak ada permission yang granted!',
        );
      }

      return grantedTypes.toList(growable: false);
    } catch (error) {
      if (error is HealthFailure) {
        rethrow;
      }
      throw PermissionDeniedFailure(
        'Gagal meminta permission health data: $error',
      );
    }
  }

  List<HealthDataType> _permissionTypesForCurrentPlatform() {
    if (Platform.isAndroid) {
      return _permissionTypesAndroid;
    }
    return _permissionTypesIos;
  }

  Future<bool> _ensureHealthDataHistoryAccess() async {
    if (_historyAccessChecked) {
      return _hasHealthDataHistoryAccess;
    }

    try {
      final hasHistoryAccess = await _health.isHealthDataHistoryAuthorized();
      if (hasHistoryAccess) {
        debugPrint('[HealthRepo] Health data history access: granted');
        _historyAccessChecked = true;
        _hasHealthDataHistoryAccess = true;
        return true;
      }

      final requested = await _health.requestHealthDataHistoryAuthorization();
      _historyAccessChecked = true;
      _hasHealthDataHistoryAccess = requested;
      debugPrint(
        '[HealthRepo] Health data history access diminta: ${requested ? 'granted' : 'denied'}',
      );
      return requested;
    } catch (error) {
      _historyAccessChecked = true;
      _hasHealthDataHistoryAccess = false;
      debugPrint(
        '[HealthRepo] Gagal cek/request history authorization: $error',
      );
      return false;
    }
  }

  List<HealthDataType> _expandFetchTypes(HealthDataType grantedPermissionType) {
    final source = Platform.isAndroid ? _fetchTypesAndroid : _fetchTypesIos;
    return source
        .where((type) {
          if (grantedPermissionType == HealthDataType.BLOOD_PRESSURE_SYSTOLIC) {
            return type == HealthDataType.BLOOD_PRESSURE_SYSTOLIC ||
                type == HealthDataType.BLOOD_PRESSURE_DIASTOLIC;
          }

          if (grantedPermissionType == HealthDataType.BODY_TEMPERATURE) {
            return type == HealthDataType.BODY_TEMPERATURE ||
                type == HealthDataType.SKIN_TEMPERATURE;
          }

          if (grantedPermissionType == HealthDataType.DISTANCE_DELTA ||
              grantedPermissionType ==
                  HealthDataType.DISTANCE_WALKING_RUNNING) {
            return type == HealthDataType.DISTANCE_DELTA ||
                type == HealthDataType.DISTANCE_WALKING_RUNNING;
          }

          if (grantedPermissionType == HealthDataType.HEART_RATE) {
            return type == HealthDataType.HEART_RATE ||
                type == HealthDataType.RESTING_HEART_RATE;
          }

          if (grantedPermissionType == HealthDataType.SLEEP_SESSION) {
            return type == HealthDataType.SLEEP_ASLEEP ||
                type == HealthDataType.SLEEP_AWAKE ||
                type == HealthDataType.SLEEP_AWAKE_IN_BED ||
                type == HealthDataType.SLEEP_DEEP ||
                type == HealthDataType.SLEEP_IN_BED ||
                type == HealthDataType.SLEEP_OUT_OF_BED ||
                type == HealthDataType.SLEEP_LIGHT ||
                type == HealthDataType.SLEEP_REM ||
                type == HealthDataType.SLEEP_SESSION ||
                type == HealthDataType.SLEEP_UNKNOWN;
          }

          return type == grantedPermissionType;
        })
        .toList(growable: false);
  }

  bool _isSparseMetricType(HealthDataType type) {
    return switch (type) {
      HealthDataType.BLOOD_OXYGEN => true,
      HealthDataType.BODY_TEMPERATURE => true,
      HealthDataType.SKIN_TEMPERATURE => true,
      HealthDataType.SLEEP_ASLEEP => true,
      HealthDataType.SLEEP_AWAKE => true,
      HealthDataType.SLEEP_AWAKE_IN_BED => true,
      HealthDataType.SLEEP_DEEP => true,
      HealthDataType.SLEEP_IN_BED => true,
      HealthDataType.SLEEP_LIGHT => true,
      HealthDataType.SLEEP_OUT_OF_BED => true,
      HealthDataType.SLEEP_REM => true,
      HealthDataType.SLEEP_SESSION => true,
      HealthDataType.SLEEP_UNKNOWN => true,
      _ => false,
    };
  }

  bool _needsLongHistoryLookup(HealthDataType type) {
    return switch (type) {
      HealthDataType.BLOOD_OXYGEN => true,
      HealthDataType.BODY_TEMPERATURE => true,
      HealthDataType.SKIN_TEMPERATURE => true,
      HealthDataType.SLEEP_ASLEEP => true,
      HealthDataType.SLEEP_AWAKE => true,
      HealthDataType.SLEEP_AWAKE_IN_BED => true,
      HealthDataType.SLEEP_DEEP => true,
      HealthDataType.SLEEP_IN_BED => true,
      HealthDataType.SLEEP_LIGHT => true,
      HealthDataType.SLEEP_OUT_OF_BED => true,
      HealthDataType.SLEEP_REM => true,
      HealthDataType.SLEEP_SESSION => true,
      HealthDataType.SLEEP_UNKNOWN => true,
      _ => false,
    };
  }

  bool _needsNativeFitCloudFallback({
    required Map<HealthMetricType, bool> permissionByMetric,
    required Map<HealthMetricType, int> usableHealthConnectRowsByMetric,
  }) {
    for (final metricType in _nativeFallbackMetrics) {
      final totalUsableRows = usableHealthConnectRowsByMetric[metricType] ?? 0;

      if (totalUsableRows == 0 ||
          _nativePrioritySparseMetrics.contains(metricType)) {
        return true;
      }
    }

    return false;
  }

  Future<List<Map<String, Object?>>> _fetchNativeFitCloudFallback({
    required DateTime startTime,
    required DateTime endTime,
    required bool realtimeOnly,
    required Map<HealthMetricType, bool> permissionByMetric,
    required Map<HealthMetricType, int> usableHealthConnectRowsByMetric,
    required Map<HealthMetricType, int> rowsFallbackByMetric,
  }) async {
    if (!Platform.isAndroid) {
      return const [];
    }

    if (!_needsNativeFitCloudFallback(
      permissionByMetric: permissionByMetric,
      usableHealthConnectRowsByMetric: usableHealthConnectRowsByMetric,
    )) {
      return const [];
    }

    if (!await _ensureNativeFitCloudBlePermissions()) {
      return const [];
    }

    try {
      final response = await _fitCloudBridgeChannel
          .invokeMapMethod<String, dynamic>('fetchNativeMetricsFallback', {
            'startTimeMillis': startTime.millisecondsSinceEpoch,
            'endTimeMillis': endTime.millisecondsSinceEpoch,
            'realtimeOnly': realtimeOnly,
          });

      if (response == null) {
        return const [];
      }

      final connected = response['connected'] == true;
      final connectionState = (response['connectionState'] ?? 'UNKNOWN')
          .toString();

      debugPrint(
        '[HealthRepo] Native FitCloud bridge status: connected=$connected, state=$connectionState',
      );

      final rawErrors = response['errors'];
      if (rawErrors is List) {
        for (final error in rawErrors) {
          debugPrint('[HealthRepo] Native FitCloud note: $error');
        }
      }

      final rawMetrics = response['metrics'];
      if (rawMetrics is! List) {
        return const [];
      }

      debugPrint(
        '[HealthRepo] Native FitCloud metrics payload count: ${rawMetrics.length}',
      );

      if (connected && rawMetrics.isEmpty) {
        debugPrint(
          '[HealthRepo] Native FitCloud connected, tetapi metrics fallback kosong.',
        );
      }

      final normalizedRows = <Map<String, Object?>>[];

      for (final rawMetric in rawMetrics) {
        if (rawMetric is! Map) {
          continue;
        }

        final typeKey = rawMetric['type']?.toString();
        if (typeKey == null) {
          continue;
        }

        final metricType = _metricTypeFromKey(typeKey);
        if (metricType == null ||
            !_nativeFallbackMetrics.contains(metricType)) {
          continue;
        }

        final hasHealthConnectRows =
            (usableHealthConnectRowsByMetric[metricType] ?? 0) > 0;

        final shouldPreferNativeSparseData = _nativePrioritySparseMetrics
            .contains(metricType);

        if (hasHealthConnectRows && !shouldPreferNativeSparseData) {
          continue;
        }

        final timestamp = (rawMetric['timestamp'] as num?)?.toInt();
        final value = (rawMetric['value'] as num?)?.toDouble();

        if (timestamp == null ||
            value == null ||
            !value.isFinite ||
            value <= 0) {
          continue;
        }

        if (timestamp < startTime.millisecondsSinceEpoch ||
            timestamp > endTime.millisecondsSinceEpoch) {
          continue;
        }

        final source = (rawMetric['source'] ?? 'fitcloud_sdk_native')
            .toString();

        normalizedRows.add({
          'value': value,
          'timestamp': timestamp,
          'type': _metricTypeKey(metricType),
          'source': source,
        });

        rowsFallbackByMetric[metricType] =
            (rowsFallbackByMetric[metricType] ?? 0) + 1;
      }

      return normalizedRows;
    } on MissingPluginException {
      debugPrint(
        '[HealthRepo] Native FitCloud bridge belum tersedia di platform ini.',
      );
      return const [];
    } catch (error) {
      debugPrint('[HealthRepo] Gagal baca native FitCloud fallback: $error');
      return const [];
    }
  }

  Future<bool> _ensureNativeFitCloudBlePermissions() async {
    try {
      final granted = await _fitCloudBridgeChannel.invokeMethod<bool>(
        'ensureBlePermissions',
      );

      if (granted == true) {
        return true;
      }

      debugPrint(
        '[HealthRepo] Native FitCloud dilewati karena permission BLE belum diizinkan.',
      );
      return false;
    } on MissingPluginException {
      debugPrint(
        '[HealthRepo] Native FitCloud bridge belum tersedia di platform ini.',
      );
      return false;
    } catch (error) {
      debugPrint('[HealthRepo] Gagal request permission BLE native: $error');
      return false;
    }
  }

  HealthMetricType? _metricTypeFromKey(String key) {
    return switch (key) {
      'active_calories' => HealthMetricType.activeCalories,
      'blood_pressure' => HealthMetricType.bloodPressure,
      'body_temperature' => HealthMetricType.bodyTemperature,
      'distance' => HealthMetricType.distance,
      'heart_rate' => HealthMetricType.heartRate,
      'oxygen_saturation' => HealthMetricType.oxygenSaturation,
      'sleep' => HealthMetricType.sleep,
      'steps' => HealthMetricType.steps,
      _ => null,
    };
  }

  List<HealthSensorDiagnosticEntity> _buildDiagnostics({
    required Map<HealthMetricType, bool> permissionByMetric,
    required Map<HealthMetricType, int> rows24hByMetric,
    required Map<HealthMetricType, int> rowsFallbackByMetric,
  }) {
    return HealthMetricType.values
        .map(
          (type) => HealthSensorDiagnosticEntity(
            type: type,
            permissionGranted: permissionByMetric[type] ?? false,
            rows24h: rows24hByMetric[type] ?? 0,
            rowsFallback: rowsFallbackByMetric[type] ?? 0,
          ),
        )
        .toList(growable: false);
  }

  Map<HealthMetricType, int> _countUsableRowsByMetric(
    List<Map<String, Object?>> rows,
  ) {
    final rowsByMetric = {
      for (final metricType in HealthMetricType.values) metricType: 0,
    };

    for (final row in rows) {
      final type = _metricTypeFromKey((row['type'] ?? '').toString());
      if (type == null) {
        continue;
      }

      rowsByMetric[type] = (rowsByMetric[type] ?? 0) + 1;
    }

    return rowsByMetric;
  }

  void _logSourceCoverage(List<HealthDataPoint> points) {
    if (points.isEmpty) {
      debugPrint('[HealthRepo] Ringkasan source: tidak ada data point');
      return;
    }

    final countsBySourceAndType = <String, int>{};
    for (final point in points) {
      final sourcePoint = point as dynamic;
      final source =
          (sourcePoint.sourceName ?? sourcePoint.sourceId ?? 'unknown')
              .toString();
      final key = '$source|${point.type.name}';
      countsBySourceAndType[key] = (countsBySourceAndType[key] ?? 0) + 1;
    }

    final sortedKeys = countsBySourceAndType.keys.toList(growable: false)
      ..sort((a, b) => a.compareTo(b));

    debugPrint('[HealthRepo] Ringkasan source x type:');
    for (final key in sortedKeys) {
      final separator = key.indexOf('|');
      final source = separator >= 0 ? key.substring(0, separator) : key;
      final typeName = separator >= 0
          ? key.substring(separator + 1)
          : 'unknown';
      final count = countsBySourceAndType[key] ?? 0;
      debugPrint('[HealthRepo] source=$source, type=$typeName, rows=$count');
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

    final value = _resolveMetricValue(point, metricType);
    if (value == null) {
      return null;
    }

    final dynamic sourcePoint = point;
    final source = (sourcePoint.sourceName ?? sourcePoint.sourceId ?? 'unknown')
        .toString();

    return {
      'value': value,
      'timestamp': point.dateFrom.millisecondsSinceEpoch,
      'type': _metricTypeKey(metricType),
      'source': source,
    };
  }

  double? _resolveMetricValue(
    HealthDataPoint point,
    HealthMetricType metricType,
  ) {
    if (metricType == HealthMetricType.sleep) {
      final durationMinutes =
          point.dateTo.difference(point.dateFrom).inMilliseconds /
          Duration.millisecondsPerMinute;

      if (!durationMinutes.isFinite || durationMinutes <= 0) {
        return null;
      }

      return durationMinutes;
    }

    final rawValue = _toDoubleValue(point.value);
    if (rawValue == null || !rawValue.isFinite) {
      return null;
    }

    return switch (metricType) {
      HealthMetricType.bodyTemperature => _normalizeBodyTemperature(rawValue),
      HealthMetricType.oxygenSaturation => _normalizeOxygenSaturation(rawValue),
      _ => rawValue,
    };
  }

  double? _normalizeBodyTemperature(double rawValue) {
    if (rawValue <= 0) {
      return null;
    }

    var normalized = rawValue;
    while (normalized > 80) {
      normalized /= 10;
    }

    if (normalized < 20 || normalized > 45) {
      return null;
    }

    return normalized;
  }

  double? _normalizeOxygenSaturation(double rawValue) {
    if (rawValue <= 0) {
      return null;
    }

    var normalized = rawValue;
    if (normalized > 100) {
      normalized = normalized <= 1000 ? normalized / 10 : normalized / 100;
    }

    if (normalized <= 0 || normalized > 100) {
      return null;
    }

    return normalized;
  }

  HealthMetricType? _mapMetricType(HealthDataType type) {
    return switch (type) {
      HealthDataType.ACTIVE_ENERGY_BURNED => HealthMetricType.activeCalories,
      HealthDataType.BLOOD_PRESSURE_SYSTOLIC => HealthMetricType.bloodPressure,
      HealthDataType.BLOOD_PRESSURE_DIASTOLIC => HealthMetricType.bloodPressure,
      HealthDataType.BODY_TEMPERATURE => HealthMetricType.bodyTemperature,
      HealthDataType.SKIN_TEMPERATURE => HealthMetricType.bodyTemperature,
      HealthDataType.DISTANCE_DELTA => HealthMetricType.distance,
      HealthDataType.DISTANCE_WALKING_RUNNING => HealthMetricType.distance,
      HealthDataType.HEART_RATE => HealthMetricType.heartRate,
      HealthDataType.RESTING_HEART_RATE => HealthMetricType.heartRate,
      HealthDataType.BLOOD_OXYGEN => HealthMetricType.oxygenSaturation,
      HealthDataType.SLEEP_ASLEEP => HealthMetricType.sleep,
      HealthDataType.SLEEP_AWAKE => HealthMetricType.sleep,
      HealthDataType.SLEEP_AWAKE_IN_BED => HealthMetricType.sleep,
      HealthDataType.SLEEP_DEEP => HealthMetricType.sleep,
      HealthDataType.SLEEP_IN_BED => HealthMetricType.sleep,
      HealthDataType.SLEEP_LIGHT => HealthMetricType.sleep,
      HealthDataType.SLEEP_OUT_OF_BED => HealthMetricType.sleep,
      HealthDataType.SLEEP_REM => HealthMetricType.sleep,
      HealthDataType.SLEEP_SESSION => HealthMetricType.sleep,
      HealthDataType.SLEEP_UNKNOWN => HealthMetricType.sleep,
      HealthDataType.STEPS => HealthMetricType.steps,
      _ => null,
    };
  }

  String _metricTypeKey(HealthMetricType type) {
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

    if (dynamicValue.temperature is num) {
      return (dynamicValue.temperature as num).toDouble();
    }

    if (dynamicValue.temperatureDelta is num) {
      return (dynamicValue.temperatureDelta as num).toDouble();
    }

    final parsed = double.tryParse(dynamicValue.toString());
    if (parsed != null) {
      return parsed;
    }

    return null;
  }
}
