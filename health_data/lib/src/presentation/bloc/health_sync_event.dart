import 'package:equatable/equatable.dart';

import '../../domain/entities/health_metric_entity.dart';

sealed class HealthSyncEvent extends Equatable {
  const HealthSyncEvent();

  @override
  List<Object?> get props => [];
}

final class HealthSyncRequested extends HealthSyncEvent {
  const HealthSyncRequested({
    this.endTime,
    this.lookback = const Duration(days: 7), // Default 7 hari
    this.backgroundRefresh = false,
  });

  final DateTime? endTime;
  final Duration lookback;
  final bool backgroundRefresh;

  @override
  List<Object?> get props => [endTime, lookback, backgroundRefresh];
}

final class HealthSyncReset extends HealthSyncEvent {
  const HealthSyncReset();
}

final class HealthConnectInstallRequested extends HealthSyncEvent {
  const HealthConnectInstallRequested();
}

final class HealthLiveModeToggled extends HealthSyncEvent {
  const HealthLiveModeToggled({required this.enabled});

  final bool enabled;

  @override
  List<Object?> get props => [enabled];
}

/// Event internal: cache lokal berhasil dimuat.
final class HealthCacheLoaded extends HealthSyncEvent {
  const HealthCacheLoaded({required this.metrics, this.syncedAt});

  final List<HealthMetricEntity> metrics;
  final DateTime? syncedAt;

  @override
  List<Object?> get props => [metrics, syncedAt];
}
