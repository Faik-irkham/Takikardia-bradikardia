import '../entities/health_metric_entity.dart';
import '../entities/health_sensor_diagnostic_entity.dart';

abstract interface class IHealthRepository {
  Future<List<HealthMetricEntity>> fetchLast24HoursMetrics({
    DateTime? endTime,
    Duration lookback = const Duration(days: 7), // Default 7 hari
  });

  Future<List<HealthSensorDiagnosticEntity>> getLastDiagnostics();

  Future<void> promptInstallHealthConnect();
}
