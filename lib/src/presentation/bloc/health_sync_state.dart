import 'package:equatable/equatable.dart';

import '../../domain/entities/arrhythmia_warning_entity.dart';
import '../../domain/entities/health_metric_entity.dart';
import '../../domain/entities/health_sensor_diagnostic_entity.dart';

enum HealthSyncStatus { initial, loading, success, failure }

class HealthSyncState extends Equatable {
  const HealthSyncState({
    this.status = HealthSyncStatus.initial,
    this.metrics = const [],
    this.diagnostics = const [],
    this.arrhythmiaWarning = const ArrhythmiaWarningEntity.none(),
    this.errorMessage,
    this.syncedAt,
    this.requiresHealthConnectInstall = false,
    this.isLiveModeEnabled = false,
  });

  final HealthSyncStatus status;
  final List<HealthMetricEntity> metrics;
  final List<HealthSensorDiagnosticEntity> diagnostics;
  final ArrhythmiaWarningEntity arrhythmiaWarning;
  final String? errorMessage;
  final DateTime? syncedAt;
  final bool requiresHealthConnectInstall;
  final bool isLiveModeEnabled;

  HealthSyncState copyWith({
    HealthSyncStatus? status,
    List<HealthMetricEntity>? metrics,
    List<HealthSensorDiagnosticEntity>? diagnostics,
    ArrhythmiaWarningEntity? arrhythmiaWarning,
    String? errorMessage,
    DateTime? syncedAt,
    bool? requiresHealthConnectInstall,
    bool? isLiveModeEnabled,
    bool clearError = false,
  }) {
    return HealthSyncState(
      status: status ?? this.status,
      metrics: metrics ?? this.metrics,
      diagnostics: diagnostics ?? this.diagnostics,
      arrhythmiaWarning: arrhythmiaWarning ?? this.arrhythmiaWarning,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      syncedAt: syncedAt ?? this.syncedAt,
      requiresHealthConnectInstall:
          requiresHealthConnectInstall ?? this.requiresHealthConnectInstall,
      isLiveModeEnabled: isLiveModeEnabled ?? this.isLiveModeEnabled,
    );
  }

  @override
  List<Object?> get props => [
    status,
    metrics,
    diagnostics,
    arrhythmiaWarning,
    errorMessage,
    syncedAt,
    requiresHealthConnectInstall,
    isLiveModeEnabled,
  ];
}
