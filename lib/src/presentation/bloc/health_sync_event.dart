import 'package:equatable/equatable.dart';

sealed class HealthSyncEvent extends Equatable {
  const HealthSyncEvent();

  @override
  List<Object?> get props => [];
}

final class HealthSyncRequested extends HealthSyncEvent {
  const HealthSyncRequested({
    this.endTime,
    this.lookback = const Duration(hours: 24),
  });

  final DateTime? endTime;
  final Duration lookback;

  @override
  List<Object?> get props => [endTime, lookback];
}

final class HealthSyncReset extends HealthSyncEvent {
  const HealthSyncReset();
}

final class HealthConnectInstallRequested extends HealthSyncEvent {
  const HealthConnectInstallRequested();
}
