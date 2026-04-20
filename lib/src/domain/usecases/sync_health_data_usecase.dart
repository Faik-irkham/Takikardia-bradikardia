import '../entities/health_metric_entity.dart';
import '../entities/health_sensor_diagnostic_entity.dart';
import '../repositories/i_health_repository.dart';

class SyncHealthDataUseCase {
  const SyncHealthDataUseCase(this._repository);

  final IHealthRepository _repository;

  Future<List<HealthMetricEntity>> call({
    DateTime? endTime,
    Duration lookback = const Duration(hours: 24),
  }) {
    return _repository.fetchLast24HoursMetrics(
      endTime: endTime,
      lookback: lookback,
    );
  }

  Future<void> promptInstallHealthConnect() {
    return _repository.promptInstallHealthConnect();
  }

  Future<List<HealthSensorDiagnosticEntity>> getLastDiagnostics() {
    return _repository.getLastDiagnostics();
  }
}
