import '../entities/health_metric_entity.dart';

abstract interface class IHealthRepository {
  Future<List<HealthMetricEntity>> fetchLast24HoursMetrics({
    DateTime? endTime,
    Duration lookback = const Duration(hours: 24),
  });

  Future<void> promptInstallHealthConnect();
}
