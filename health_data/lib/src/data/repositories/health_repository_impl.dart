import 'dart:isolate';
import 'dart:io';

import 'package:flutter/foundation.dart';
// import 'package:flutter/services.dart'; // SDK FitCloud — dinonaktifkan, gunakan Health Connect
// ignore_for_file: unused_field, unused_element

import 'package:health/health.dart';

import '../../core/error/health_failures.dart';
import '../../domain/entities/health_metric_entity.dart';
import '../../domain/entities/health_sensor_diagnostic_entity.dart';
import '../../domain/repositories/i_health_repository.dart';
import '../models/health_metric_model.dart';

class HealthRepositoryImpl implements IHealthRepository {
  HealthRepositoryImpl({Health? health}) : _health = health ?? Health();

  // SDK FitCloud — dinonaktifkan, gunakan Health Connect
  // static const MethodChannel _fitCloudBridgeChannel = MethodChannel(
  //   'com.example.health_data/fitcloud_bridge',
  // );

  final Health _health;
  bool _isConfigured = false;
  bool _historyAccessChecked = false;
  bool _hasHealthDataHistoryAccess = false;
  bool _backgroundReadChecked = false;
  bool _hasBackgroundReadAccess = false;
  List<HealthSensorDiagnosticEntity> _lastDiagnostics = const [];

  // Cache untuk permission agar tidak perlu check setiap kali
  List<HealthDataType>? _cachedGrantedTypes;
  DateTime? _lastPermissionCheck;
  static const Duration _permissionCacheDuration = Duration(minutes: 30);

  // Tracking untuk change detection
  DateTime? _lastSuccessfulFetchTime;
  DateTime? _lastFetchAttemptTime;
  static const Duration _minFetchInterval = Duration(seconds: 10);

  // SDK FitCloud — dinonaktifkan, gunakan Health Connect
  // static const Set<HealthMetricType> _nativeFallbackMetrics = {
  //   HealthMetricType.bloodPressure,
  //   HealthMetricType.bodyTemperature,
  //   HealthMetricType.oxygenSaturation,
  //   HealthMetricType.distance,
  //   HealthMetricType.heartRate,
  //   HealthMetricType.sleep,
  //   HealthMetricType.steps,
  // };

  // SDK FitCloud — dinonaktifkan, gunakan Health Connect
  // static const Set<HealthMetricType> _nativePrioritySparseMetrics = {
  //   HealthMetricType.bodyTemperature,
  //   HealthMetricType.oxygenSaturation,
  //   HealthMetricType.sleep,
  // };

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
  static const Duration _sparseMetricsMaxLookback = Duration(days: 365 * 3);
  // SDK FitCloud — dinonaktifkan, gunakan Health Connect
  // static const Duration _nativeRealtimeThreshold = Duration(minutes: 15);
  // static const Duration _nativeRealtimeSparseLookback = Duration(hours: 6);
  static const Duration _backgroundRefreshThreshold = Duration(minutes: 15);

  @override
  Future<List<HealthMetricEntity>> fetchLast24HoursMetrics({
    DateTime? endTime,
    Duration lookback = const Duration(days: 7), // Default 7 hari
  }) async {
    await _ensureConfigured();

    final now = endTime ?? DateTime.now();

    // Untuk background refresh, hanya ambil data baru sejak fetch terakhir
    final isBackgroundRefresh = lookback <= _backgroundRefreshThreshold;

    // Skip jika fetch terlalu sering (throttling)
    if (isBackgroundRefresh && _lastFetchAttemptTime != null) {
      final timeSinceLastAttempt = now.difference(_lastFetchAttemptTime!);
      if (timeSinceLastAttempt < _minFetchInterval) {
        debugPrint(
          '[HealthRepo] Skip fetch: terlalu cepat (${timeSinceLastAttempt.inSeconds}s < ${_minFetchInterval.inSeconds}s)',
        );
        return const []; // Return empty, bloc akan skip update
      }
    }

    _lastFetchAttemptTime = now;

    DateTime from;

    if (isBackgroundRefresh && _lastSuccessfulFetchTime != null) {
      // Hanya ambil data yang lebih baru dari fetch terakhir
      from = _lastSuccessfulFetchTime!;
      debugPrint(
        '[HealthRepo] Background refresh: hanya ambil data baru sejak ${from.toIso8601String()}',
      );
    } else {
      // Full fetch untuk initial load atau manual refresh
      from = now.subtract(lookback);
      debugPrint(
        '[HealthRepo] Full fetch: ambil data dari ${from.toIso8601String()}',
      );
    }

    // SDK FitCloud — dinonaktifkan, gunakan Health Connect
    // final isNativeRealtimeRequest =
    //     Platform.isAndroid && lookback <= _backgroundRefreshThreshold;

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

    // SDK FitCloud — dinonaktifkan, gunakan Health Connect
    // if (!hasHealthPermissions && Platform.isAndroid) {
    //   debugPrint(
    //     '[HealthRepo] Permission Health Connect kosong, lanjutkan dengan fallback native FitCloud.',
    //   );
    // }
    if (!hasHealthPermissions && Platform.isAndroid) {
      _lastDiagnostics = _buildDiagnostics(
        permissionByMetric: permissionByMetric,
        rows24hByMetric: rows24hByMetric,
        rowsFallbackByMetric: rowsFallbackByMetric,
      );
      throw const PermissionDeniedFailure(
        'Tidak ada permission health data yang disetujui. Silakan izinkan minimal satu sensor di Health Connect.',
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
      debugPrint(
        '[HealthRepo] Mode: ${isBackgroundRefresh ? 'background refresh (incremental)' : 'full fetch'}',
      );
      if (Platform.isAndroid) {
        debugPrint(
          '[HealthRepo] History access status: ${hasHistoryAccess ? 'granted' : 'denied/not-required'}',
        );
      }
      debugPrint(
        '[HealthRepo] Permission granted untuk ${grantedTypes.length} tipe: ${grantedTypes.map((t) => t.name).join(", ")}',
      );

      // Fetch semua tipe sekaligus dalam satu call untuk menghindari rate limit.
      // flutter_health memanggil getGrantedPermissions di setiap readRecords,
      // sehingga loop per-tipe menghabiskan quota dengan cepat.
      // Satu batch call = satu getGrantedPermissions + satu readRecords per tipe.
      try {
        debugPrint('[HealthRepo] → Batch fetch ${grantedTypes.length} tipe...');
        final batchPoints = await _health.getHealthDataFromTypes(
          startTime: from,
          endTime: now,
          types: grantedTypes,
        );
        points.addAll(batchPoints);
        debugPrint('[HealthRepo] Batch fetch: ${batchPoints.length} rows');

        // Update rows24hByMetric dari batch result
        for (final point in batchPoints) {
          final metricType = _mapMetricType(point.type);
          if (metricType != null) {
            rows24hByMetric[metricType] =
                (rows24hByMetric[metricType] ?? 0) + 1;
          }
        }
      } catch (error) {
        debugPrint('[HealthRepo] ✗ Batch fetch gagal: $error');
      }

      // Fallback untuk sparse metrics (suhu, SpO2, sleep) jika tidak ada data.
      // Hanya untuk full fetch, bukan background refresh.
      if (!isBackgroundRefresh) {
        final sparseTypes = grantedTypes
            .where(_isSparseMetricType)
            .toList(growable: false);

        final sparseWithNoData = sparseTypes
            .where((type) {
              final metricType = _mapMetricType(type);
              return metricType != null &&
                  (rows24hByMetric[metricType] ?? 0) == 0;
            })
            .toList(growable: false);

        if (sparseWithNoData.isNotEmpty) {
          debugPrint(
            '[HealthRepo] Fallback 30d untuk ${sparseWithNoData.length} sparse types: ${sparseWithNoData.map((t) => t.name).join(", ")}',
          );
          try {
            final fallbackFrom = now.subtract(_sparseMetricsFallbackLookback);
            final fallbackPoints = await _health.getHealthDataFromTypes(
              startTime: fallbackFrom,
              endTime: now,
              types: sparseWithNoData,
            );
            points.addAll(fallbackPoints);
            debugPrint(
              '[HealthRepo] Fallback 30d: ${fallbackPoints.length} rows',
            );

            for (final point in fallbackPoints) {
              final metricType = _mapMetricType(point.type);
              if (metricType != null) {
                rowsFallbackByMetric[metricType] =
                    (rowsFallbackByMetric[metricType] ?? 0) + 1;
              }
            }

            // Extended fallback jika masih kosong dan history access granted
            if (fallbackPoints.isEmpty && hasHistoryAccess) {
              final stillEmpty = sparseWithNoData
                  .where((type) {
                    final metricType = _mapMetricType(type);
                    return metricType != null &&
                        (rowsFallbackByMetric[metricType] ?? 0) == 0;
                  })
                  .toList(growable: false);

              if (stillEmpty.isNotEmpty) {
                debugPrint(
                  '[HealthRepo] Fallback 3y untuk ${stillEmpty.length} tipe: ${stillEmpty.map((t) => t.name).join(", ")}',
                );
                try {
                  final maxFrom = now.subtract(_sparseMetricsMaxLookback);
                  final extendedPoints = await _health.getHealthDataFromTypes(
                    startTime: maxFrom,
                    endTime: now,
                    types: stillEmpty,
                  );
                  points.addAll(extendedPoints);
                  debugPrint(
                    '[HealthRepo] Fallback 3y: ${extendedPoints.length} rows',
                  );

                  for (final point in extendedPoints) {
                    final metricType = _mapMetricType(point.type);
                    if (metricType != null) {
                      rowsFallbackByMetric[metricType] =
                          (rowsFallbackByMetric[metricType] ?? 0) + 1;
                    }
                  }
                } catch (error) {
                  debugPrint('[HealthRepo] ✗ Fallback 3y gagal: $error');
                }
              }
            }
          } catch (error) {
            debugPrint('[HealthRepo] ✗ Fallback 30d gagal: $error');
          }
        }
      }

      debugPrint('[HealthRepo] Total data points diambil: ${points.length}');
      debugPrint('[HealthRepo] Health Connect rows: ${points.length}');

      // Log breakdown per metric type
      final countByMetric = <HealthMetricType, int>{};
      for (final point in points) {
        final metricType = _mapMetricType(point.type);
        if (metricType != null) {
          countByMetric[metricType] = (countByMetric[metricType] ?? 0) + 1;
        }
      }
      if (countByMetric.isNotEmpty) {
        debugPrint('[HealthRepo] Breakdown per metric:');
        for (final entry in countByMetric.entries) {
          debugPrint('[HealthRepo]   ${entry.key.name}: ${entry.value} rows');
        }
      }

      _logSourceCoverage(points);

      final healthConnectRows = points
          .map((point) => _pointToPrimitiveMap(point))
          .whereType<Map<String, Object?>>()
          .toList(growable: false);

      // SDK FitCloud — dinonaktifkan, gunakan Health Connect
      // final usableHealthConnectRowsByMetric = _countUsableRowsByMetric(healthConnectRows);
      // final nativeFallbackRows = await _fetchNativeFitCloudFallback(
      //   startTime: isNativeRealtimeRequest
      //       ? now.subtract(_nativeRealtimeSparseLookback)
      //       : now.subtract(_sparseMetricsMaxLookback),
      //   endTime: now,
      //   realtimeOnly: isNativeRealtimeRequest,
      //   permissionByMetric: permissionByMetric,
      //   usableHealthConnectRowsByMetric: usableHealthConnectRowsByMetric,
      //   rowsFallbackByMetric: rowsFallbackByMetric,
      // );
      // if (nativeFallbackRows.isNotEmpty) {
      //   debugPrint(
      //     '[HealthRepo] Native fallback FitCloud menambah ${nativeFallbackRows.length} rows',
      //   );
      // }
      // if (!hasHealthPermissions && nativeFallbackRows.isEmpty) {
      //   _lastDiagnostics = _buildDiagnostics(
      //     permissionByMetric: permissionByMetric,
      //     rows24hByMetric: rows24hByMetric,
      //     rowsFallbackByMetric: rowsFallbackByMetric,
      //   );
      //   throw const PermissionDeniedFailure(
      //     'Permission Health Connect belum diberikan dan fallback native FitCloud belum mengembalikan data.',
      //   );
      // }
      final nativeFallbackRows = <Map<String, Object?>>[];

      _lastDiagnostics = _buildDiagnostics(
        permissionByMetric: permissionByMetric,
        rows24hByMetric: rows24hByMetric,
        rowsFallbackByMetric: rowsFallbackByMetric,
      );

      final List<Map<String, Object?>> rawEntries = [
        ...healthConnectRows,
        ...nativeFallbackRows,
      ];

      debugPrint(
        '[HealthRepo] Total raw entries sebelum deduplikasi: ${rawEntries.length} (HC: ${healthConnectRows.length})',
      );

      final normalizedMaps = await Isolate.run<List<Map<String, Object?>>>(() {
        return _normalizeAndDeduplicate(rawEntries);
      });

      debugPrint(
        '[HealthRepo] Total metrics setelah normalisasi & deduplikasi: ${normalizedMaps.length}',
      );

      // Update tracking untuk change detection
      final hasNewData = isBackgroundRefresh
          ? normalizedMaps.isNotEmpty
          : true; // Full fetch selalu dianggap ada data

      if (hasNewData) {
        _lastSuccessfulFetchTime = now;
        debugPrint(
          '[HealthRepo] Update last fetch time: ${now.toIso8601String()}, count: ${normalizedMaps.length}',
        );
      } else {
        debugPrint('[HealthRepo] Tidak ada data baru sejak fetch terakhir');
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
    // Gunakan cache jika masih valid untuk menghindari rate limiting
    if (_cachedGrantedTypes != null && _lastPermissionCheck != null) {
      final cacheAge = DateTime.now().difference(_lastPermissionCheck!);
      if (cacheAge < _permissionCacheDuration) {
        debugPrint(
          '[HealthRepo] Menggunakan cached permissions (age: ${cacheAge.inSeconds}s)',
        );
        return _cachedGrantedTypes!;
      }
    }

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

        // CATATAN: historical access ditunda sampai permission sensor diminta.
        // Health Connect menonaktifkan tombol "Izinkan" pada dialog historical
        // access bila aplikasi belum punya permission sensor aktif, sehingga
        // user terpaksa menolak.
      }

      final permissionTypes = _permissionTypesForCurrentPlatform();
      debugPrint(
        '[HealthRepo] Memulai request permission untuk ${permissionTypes.length} tipe data: ${permissionTypes.map((t) => t.name).join(", ")}',
      );

      final grantedTypes = <HealthDataType>{};

      try {
        final allPermissions = List.filled(
          permissionTypes.length,
          HealthDataAccess.READ,
        );

        final allGranted = await _health.hasPermissions(
          permissionTypes,
          permissions: allPermissions,
        );

        if (allGranted == true) {
          // Semua permission sudah granted
          for (final type in permissionTypes) {
            grantedTypes.addAll(_expandFetchTypes(type));
          }
          debugPrint('[HealthRepo] ✓ Semua permission sudah aktif');
        } else {
          // Request semua sekaligus — satu dialog untuk semua permission
          debugPrint('[HealthRepo] Meminta semua permission sekaligus...');
          await _health.requestAuthorization(
            permissionTypes,
            permissions: allPermissions,
          );
          // Setelah request, asumsikan semua granted.
          // Verifikasi per-tipe dihindari karena setiap panggilan hasPermissions
          // menghabiskan quota Health Connect (getGrantedPermissions).
          // Health Connect akan menolak readRecords individual jika permission tidak ada.
          for (final type in permissionTypes) {
            grantedTypes.addAll(_expandFetchTypes(type));
          }
          debugPrint('[HealthRepo] Permission diminta, lanjutkan fetch');
        }
      } catch (error) {
        final errorMsg = error.toString();
        if (errorMsg.contains('Rate limited') || errorMsg.contains('quota')) {
          debugPrint('[HealthRepo] ⚠ Rate limited saat check permission batch');
          if (_cachedGrantedTypes != null) {
            debugPrint(
              '[HealthRepo] Menggunakan cached permissions karena rate limit',
            );
            return _cachedGrantedTypes!;
          }
          // Cache kosong — asumsikan semua granted, fetch akan gagal gracefully
          debugPrint(
            '[HealthRepo] ⚠ Cache kosong, asumsikan semua permission granted',
          );
          for (final type in permissionTypes) {
            grantedTypes.addAll(_expandFetchTypes(type));
          }
        } else {
          debugPrint('[HealthRepo] ⚠ Error saat request permission: $error');
        }
      }

      debugPrint('[HealthRepo] ═══ Ringkasan Permission ═══');
      debugPrint(
        '[HealthRepo] ✓ Di-grant: ${grantedTypes.isNotEmpty ? grantedTypes.map((t) => t.name).join(", ") : "TIDAK ADA"}',
      );
      debugPrint('[HealthRepo] Total granted: ${grantedTypes.length} tipe');

      if (grantedTypes.isEmpty) {
        debugPrint(
          '[HealthRepo] ❌ PERHATIAN: Tidak ada permission yang granted!',
        );
      }

      // Cache hasil permission check
      final grantedList = grantedTypes.toList(growable: false);
      _cachedGrantedTypes = grantedList;
      _lastPermissionCheck = DateTime.now();
      debugPrint(
        '[HealthRepo] Permission cached untuk ${_permissionCacheDuration.inMinutes} menit',
      );

      // Historical access baru diminta SETELAH sensor permission di-grant.
      // Kalau dilakukan duluan, tombol "Izinkan" pada dialog historical
      // dikunci oleh Health Connect karena belum ada permission sensor aktif.
      if (Platform.isAndroid && grantedList.isNotEmpty) {
        await _ensureHealthDataHistoryAccess();
        await _ensureBackgroundReadAccess();
      }

      return grantedList;
    } catch (error) {
      // Jika error dan ada cache, gunakan cache
      if (_cachedGrantedTypes != null) {
        debugPrint(
          '[HealthRepo] Error saat request permission, menggunakan cache',
        );
        return _cachedGrantedTypes!;
      }

      final errorMsg = error.toString();
      if (errorMsg.contains('Rate limited') || errorMsg.contains('quota')) {
        // Rate limit saat cache kosong — asumsikan semua permission granted
        // agar app tidak crash. Fetch individual akan gagal gracefully jika
        // permission memang tidak ada.
        debugPrint(
          '[HealthRepo] ⚠ Rate limited saat cek permission & cache kosong, asumsikan semua granted',
        );
        final fallbackTypes = _permissionTypesForCurrentPlatform()
            .expand(_expandFetchTypes)
            .toList(growable: false);
        _cachedGrantedTypes = fallbackTypes;
        _lastPermissionCheck = DateTime.now();
        return fallbackTypes;
      }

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

  /// Minta izin `READ_HEALTH_DATA_IN_BACKGROUND` (Android 14+).
  ///
  /// Tanpa izin ini, pemanggilan `readRecords` saat aplikasi di background
  /// akan gagal dengan RemoteException "must be in foreground to read the
  /// following data types". Idempoten — dipanggil sekali saja.
  Future<bool> _ensureBackgroundReadAccess() async {
    if (_backgroundReadChecked) {
      return _hasBackgroundReadAccess;
    }

    try {
      final available = await _health.isHealthDataInBackgroundAvailable();
      if (!available) {
        debugPrint(
          '[HealthRepo] Background read API belum tersedia di device ini.',
        );
        _backgroundReadChecked = true;
        _hasBackgroundReadAccess = false;
        return false;
      }

      final authorized = await _health.isHealthDataInBackgroundAuthorized();
      if (authorized) {
        debugPrint('[HealthRepo] Background read access: granted');
        _backgroundReadChecked = true;
        _hasBackgroundReadAccess = true;
        return true;
      }

      final requested =
          await _health.requestHealthDataInBackgroundAuthorization();
      _backgroundReadChecked = true;
      _hasBackgroundReadAccess = requested;
      debugPrint(
        '[HealthRepo] Background read access diminta: '
        '${requested ? 'granted' : 'denied'}',
      );
      return requested;
    } catch (error) {
      _backgroundReadChecked = true;
      _hasBackgroundReadAccess = false;
      debugPrint(
        '[HealthRepo] Gagal cek/request background read authorization: $error',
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

  // SDK FitCloud — dinonaktifkan, gunakan Health Connect
  // bool _needsNativeFitCloudFallback({
  //   required Map<HealthMetricType, bool> permissionByMetric,
  //   required Map<HealthMetricType, int> usableHealthConnectRowsByMetric,
  // }) { ... }
  //
  // Future<List<Map<String, Object?>>> _fetchNativeFitCloudFallback({
  //   required DateTime startTime,
  //   required DateTime endTime,
  //   required bool realtimeOnly,
  //   required Map<HealthMetricType, bool> permissionByMetric,
  //   required Map<HealthMetricType, int> usableHealthConnectRowsByMetric,
  //   required Map<HealthMetricType, int> rowsFallbackByMetric,
  // }) async { ... }
  //
  // Future<bool> _ensureNativeFitCloudBlePermissions() async { ... }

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
      final total = d.rows24h + d.rowsFallback;
      debugPrint(
        '[HealthRepo] $status ${d.type.name}: ${d.permissionGranted ? 'granted' : 'denied'}, 24h=${d.rows24h}, fallback=${d.rowsFallback}, total=$total',
      );
    }

    return diagnostics;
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
