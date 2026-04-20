import '../../domain/entities/health_metric_entity.dart';

class HealthMetricModel extends HealthMetricEntity {
  const HealthMetricModel({
    required super.value,
    required super.timestamp,
    required super.type,
    required super.source,
  });

  factory HealthMetricModel.fromNormalizedMap(Map<String, Object?> map) {
    final metricType = switch ((map['type'] ?? '').toString()) {
      'active_calories' => HealthMetricType.activeCalories,
      'blood_pressure' => HealthMetricType.bloodPressure,
      'body_temperature' => HealthMetricType.bodyTemperature,
      'distance' => HealthMetricType.distance,
      'heart_rate' => HealthMetricType.heartRate,
      'oxygen_saturation' => HealthMetricType.oxygenSaturation,
      'sleep' => HealthMetricType.sleep,
      'steps' => HealthMetricType.steps,
      _ => HealthMetricType.heartRate,
    };

    return HealthMetricModel(
      value: (map['value'] as num).toDouble(),
      timestamp: DateTime.fromMillisecondsSinceEpoch(map['timestamp'] as int),
      type: metricType,
      source: (map['source'] ?? 'unknown').toString(),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'value': value,
      'timestamp': timestamp.toIso8601String(),
      'type': switch (type) {
        HealthMetricType.activeCalories => 'active_calories',
        HealthMetricType.bloodPressure => 'blood_pressure',
        HealthMetricType.bodyTemperature => 'body_temperature',
        HealthMetricType.distance => 'distance',
        HealthMetricType.heartRate => 'heart_rate',
        HealthMetricType.oxygenSaturation => 'oxygen_saturation',
        HealthMetricType.sleep => 'sleep',
        HealthMetricType.steps => 'steps',
      },
      'source': source,
    };
  }
}
