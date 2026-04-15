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
      'heart_rate' => HealthMetricType.heartRate,
      _ => HealthMetricType.steps,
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
        HealthMetricType.heartRate => 'heart_rate',
        HealthMetricType.steps => 'steps',
      },
      'source': source,
    };
  }
}
