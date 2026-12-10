import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:health/health.dart';

import '../../../core/error/health_failures.dart';
import '../constants/health_fetch_constants.dart';

class HealthPermissionManager {
  HealthPermissionManager(this._health);

  final Health _health;

  List<HealthDataType>? _cachedGrantedTypes;
  DateTime? _lastPermissionCheck;
  bool _historyAccessChecked = false;
  bool _hasHealthDataHistoryAccess = false;
  bool _backgroundReadChecked = false;
  bool _hasBackgroundReadAccess = false;

  /// Request dan cache permission untuk platform saat ini.
  Future<List<HealthDataType>> requestPermissions() async {
    if (_cachedGrantedTypes != null && _lastPermissionCheck != null) {
      final cacheAge = DateTime.now().difference(_lastPermissionCheck!);
      if (cacheAge < HealthFetchConstants.permissionCacheDuration) {
        debugPrint(
          '[PermissionManager] Menggunakan cached permissions (age: ${cacheAge.inSeconds}s)',
        );
        return _cachedGrantedTypes!;
      }
    }

    try {
      if (Platform.isAndroid) {
        await _checkHealthConnectAvailability();
      }

      final permissionTypes = _permissionTypesForCurrentPlatform();
      debugPrint(
        '[PermissionManager] Request permission untuk ${permissionTypes.length} tipe',
      );

      final grantedTypes = await _resolveGrantedTypes(permissionTypes);

      debugPrint(
        '[PermissionManager] ✓ Granted: ${grantedTypes.isNotEmpty ? grantedTypes.map((t) => t.name).join(", ") : "TIDAK ADA"}',
      );

      final grantedList = grantedTypes.toList(growable: false);
      _cachedGrantedTypes = grantedList;
      _lastPermissionCheck = DateTime.now();

      if (Platform.isAndroid && grantedList.isNotEmpty) {
        await ensureHealthDataHistoryAccess();
        await ensureBackgroundReadAccess();
      }

      return grantedList;
    } catch (error) {
      if (_cachedGrantedTypes != null) {
        debugPrint('[PermissionManager] Error, menggunakan cache');
        return _cachedGrantedTypes!;
      }

      final errorMsg = error.toString();
      if (errorMsg.contains('Rate limited') || errorMsg.contains('quota')) {
        debugPrint('[PermissionManager] Rate limited & cache kosong, asumsikan semua granted');
        final fallbackTypes = _permissionTypesForCurrentPlatform()
            .expand(_expandFetchTypes)
            .toList(growable: false);
        _cachedGrantedTypes = fallbackTypes;
        _lastPermissionCheck = DateTime.now();
        return fallbackTypes;
      }

      if (error is HealthFailure) rethrow;
      throw PermissionDeniedFailure('Gagal meminta permission: $error');
    }
  }

  Future<void> _checkHealthConnectAvailability() async {
    final status = await _health.getHealthConnectSdkStatus();
    if (status != HealthConnectSdkStatus.sdkAvailable) {
      final message = switch (status) {
        HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired =>
          'Google Health Connect perlu update dari Play Store.',
        HealthConnectSdkStatus.sdkUnavailable =>
          'Google Health Connect belum tersedia/aktif di perangkat ini.',
        null =>
          'Status Google Health Connect tidak dapat dibaca.',
        _ => 'Google Health Connect belum siap digunakan.',
      };
      throw HealthConnectUnavailableFailure(message);
    }
  }

  Future<Set<HealthDataType>> _resolveGrantedTypes(
    List<HealthDataType> permissionTypes,
  ) async {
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
        for (final type in permissionTypes) {
          grantedTypes.addAll(_expandFetchTypes(type));
        }
        debugPrint('[PermissionManager] ✓ Semua permission sudah aktif');
      } else {
        debugPrint('[PermissionManager] Meminta semua permission sekaligus...');
        await _health.requestAuthorization(
          permissionTypes,
          permissions: allPermissions,
        );
        for (final type in permissionTypes) {
          grantedTypes.addAll(_expandFetchTypes(type));
        }
        debugPrint('[PermissionManager] Permission diminta, lanjutkan fetch');
      }
    } catch (error) {
      final errorMsg = error.toString();
      if (errorMsg.contains('Rate limited') || errorMsg.contains('quota')) {
        debugPrint('[PermissionManager] Rate limited saat check permission batch');
        if (_cachedGrantedTypes != null) return _cachedGrantedTypes!.toSet();
        for (final type in permissionTypes) {
          grantedTypes.addAll(_expandFetchTypes(type));
        }
      } else {
        debugPrint('[PermissionManager] Error saat request permission: $error');
      }
    }

    return grantedTypes;
  }

  Future<bool> ensureHealthDataHistoryAccess() async {
    if (_historyAccessChecked) return _hasHealthDataHistoryAccess;

    try {
      final hasAccess = await _health.isHealthDataHistoryAuthorized();
      if (hasAccess) {
        _historyAccessChecked = true;
        _hasHealthDataHistoryAccess = true;
        debugPrint('[PermissionManager] History access: granted');
        return true;
      }

      final requested = await _health.requestHealthDataHistoryAuthorization();
      _historyAccessChecked = true;
      _hasHealthDataHistoryAccess = requested;
      debugPrint('[PermissionManager] History access diminta: ${requested ? 'granted' : 'denied'}');
      return requested;
    } catch (error) {
      _historyAccessChecked = true;
      _hasHealthDataHistoryAccess = false;
      debugPrint('[PermissionManager] Gagal cek history access: $error');
      return false;
    }
  }

  /// Minta izin `READ_HEALTH_DATA_IN_BACKGROUND` (Android 14+).
  Future<bool> ensureBackgroundReadAccess() async {
    if (_backgroundReadChecked) return _hasBackgroundReadAccess;

    try {
      final available = await _health.isHealthDataInBackgroundAvailable();
      if (!available) {
        _backgroundReadChecked = true;
        _hasBackgroundReadAccess = false;
        debugPrint('[PermissionManager] Background read API belum tersedia');
        return false;
      }

      final authorized = await _health.isHealthDataInBackgroundAuthorized();
      if (authorized) {
        _backgroundReadChecked = true;
        _hasBackgroundReadAccess = true;
        debugPrint('[PermissionManager] Background read access: granted');
        return true;
      }

      final requested = await _health.requestHealthDataInBackgroundAuthorization();
      _backgroundReadChecked = true;
      _hasBackgroundReadAccess = requested;
      debugPrint('[PermissionManager] Background read access diminta: ${requested ? 'granted' : 'denied'}');
      return requested;
    } catch (error) {
      _backgroundReadChecked = true;
      _hasBackgroundReadAccess = false;
      debugPrint('[PermissionManager] Gagal cek background read access: $error');
      return false;
    }
  }

  List<HealthDataType> _permissionTypesForCurrentPlatform() {
    return Platform.isAndroid
        ? HealthFetchConstants.permissionTypesAndroid
        : HealthFetchConstants.permissionTypesIos;
  }

  List<HealthDataType> _expandFetchTypes(HealthDataType grantedPermissionType) {
    final source = Platform.isAndroid
        ? HealthFetchConstants.fetchTypesAndroid
        : HealthFetchConstants.fetchTypesIos;

    return source.where((type) {
      if (grantedPermissionType == HealthDataType.BLOOD_PRESSURE_SYSTOLIC) {
        return type == HealthDataType.BLOOD_PRESSURE_SYSTOLIC ||
            type == HealthDataType.BLOOD_PRESSURE_DIASTOLIC;
      }
      if (grantedPermissionType == HealthDataType.BODY_TEMPERATURE) {
        return type == HealthDataType.BODY_TEMPERATURE ||
            type == HealthDataType.SKIN_TEMPERATURE;
      }
      if (grantedPermissionType == HealthDataType.DISTANCE_DELTA ||
          grantedPermissionType == HealthDataType.DISTANCE_WALKING_RUNNING) {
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
    }).toList(growable: false);
  }
}
