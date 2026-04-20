import 'package:equatable/equatable.dart';

import '../../domain/entities/health_metric_entity.dart';
import '../../domain/entities/health_sensor_diagnostic_entity.dart';

enum HealthSyncStatus { initial, loading, success, failure }

class HealthSyncState extends Equatable {
  const HealthSyncState({
    this.status = HealthSyncStatus.initial,
    this.metrics = const [],
    this.diagnostics = const [],
    this.errorMessage,
    this.syncedAt,
    this.requiresHealthConnectInstall = false,
  });

  final HealthSyncStatus status;
  final List<HealthMetricEntity> metrics;
  final List<HealthSensorDiagnosticEntity> diagnostics;
  final String? errorMessage;
  final DateTime? syncedAt;
  final bool requiresHealthConnectInstall;

  HealthSyncState copyWith({
    HealthSyncStatus? status,
    List<HealthMetricEntity>? metrics,
    List<HealthSensorDiagnosticEntity>? diagnostics,
    String? errorMessage,
    DateTime? syncedAt,
    bool? requiresHealthConnectInstall,
    bool clearError = false,
  }) {
    return HealthSyncState(
      status: status ?? this.status,
      metrics: metrics ?? this.metrics,
      diagnostics: diagnostics ?? this.diagnostics,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      syncedAt: syncedAt ?? this.syncedAt,
      requiresHealthConnectInstall:
          requiresHealthConnectInstall ?? this.requiresHealthConnectInstall,
    );
  }

  @override
  List<Object?> get props => [
    status,
    metrics,
    diagnostics,
    errorMessage,
    syncedAt,
    requiresHealthConnectInstall,
  ];
}
