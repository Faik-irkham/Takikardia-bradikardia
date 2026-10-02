import 'package:equatable/equatable.dart';

enum HealthMetricType {
  activeCalories,
  bloodPressure,
  bodyTemperature,
  distance,
  heartRate,
  oxygenSaturation,
  sleep,
  steps,
}

class HealthMetricEntity extends Equatable {
  const HealthMetricEntity({
    required this.value,
    required this.timestamp,
    required this.type,
    required this.source,
  });

  final double value;
  final DateTime timestamp;
  final HealthMetricType type;
  final String source;

  @override
  List<Object> get props => [value, timestamp, type, source];
}
