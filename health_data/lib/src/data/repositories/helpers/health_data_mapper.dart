import 'package:health/health.dart';

import '../../../domain/entities/health_metric_entity.dart';

class HealthDataMapper {
  const HealthDataMapper._();

  /// Map dari HealthDataType ke HealthMetricType
  static HealthMetricType? toMetricType(HealthDataType type) {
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

  /// Map dari HealthMetricType ke string key
  static String metricTypeToKey(HealthMetricType type) {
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

  /// Map dari string key ke HealthMetricType
  static HealthMetricType? keyToMetricType(String key) {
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

  /// Check apakah tipe data ini sparse (jarang ada datanya)
  static bool isSparseMetricType(HealthDataType type) {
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

  /// Resolve value dari HealthDataPoint
  static double? resolveMetricValue(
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

  static double? _normalizeBodyTemperature(double rawValue) {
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

  static double? _normalizeOxygenSaturation(double rawValue) {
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

  static double? _toDoubleValue(dynamic value) {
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

  /// Convert HealthDataPoint ke primitive map
  static Map<String, Object?>? pointToPrimitiveMap(HealthDataPoint point) {
    final metricType = toMetricType(point.type);
    if (metricType == null) {
      return null;
    }

    final value = resolveMetricValue(point, metricType);
    if (value == null) {
      return null;
    }

    final dynamic sourcePoint = point;
    final source =
        (sourcePoint.sourceName ?? sourcePoint.sourceId ?? 'unknown').toString();

    return {
      'value': value,
      'timestamp': point.dateFrom.millisecondsSinceEpoch,
      'type': metricTypeToKey(metricType),
      'source': source,
    };
  }
}
