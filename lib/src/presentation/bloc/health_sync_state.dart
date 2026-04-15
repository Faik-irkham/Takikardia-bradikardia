import 'package:equatable/equatable.dart';

import '../../domain/entities/health_metric_entity.dart';

enum HealthSyncStatus { initial, loading, success, failure }

class HealthSyncState extends Equatable {
  const HealthSyncState({
    this.status = HealthSyncStatus.initial,
    this.metrics = const [],
    this.errorMessage,
    this.syncedAt,
    this.requiresHealthConnectInstall = false,
  });

  final HealthSyncStatus status;
  final List<HealthMetricEntity> metrics;
  final String? errorMessage;
  final DateTime? syncedAt;
  final bool requiresHealthConnectInstall;

  HealthSyncState copyWith({
    HealthSyncStatus? status,
    List<HealthMetricEntity>? metrics,
    String? errorMessage,
    DateTime? syncedAt,
    bool? requiresHealthConnectInstall,
    bool clearError = false,
  }) {
    return HealthSyncState(
      status: status ?? this.status,
      metrics: metrics ?? this.metrics,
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
    errorMessage,
    syncedAt,
    requiresHealthConnectInstall,
  ];
}
