import 'package:equatable/equatable.dart';

import 'health_metric_entity.dart';

class HealthSensorDiagnosticEntity extends Equatable {
  const HealthSensorDiagnosticEntity({
    required this.type,
    required this.permissionGranted,
    required this.rows24h,
    required this.rowsFallback,
  });

  final HealthMetricType type;
  final bool permissionGranted;
  final int rows24h;
  final int rowsFallback;

  @override
  List<Object> get props => [type, permissionGranted, rows24h, rowsFallback];
}
