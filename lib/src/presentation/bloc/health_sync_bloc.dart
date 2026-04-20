import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/error/health_failures.dart';
import '../../domain/usecases/sync_health_data_usecase.dart';
import 'health_sync_event.dart';
import 'health_sync_state.dart';

class HealthSyncBloc extends Bloc<HealthSyncEvent, HealthSyncState> {
  HealthSyncBloc({required SyncHealthDataUseCase syncHealthDataUseCase})
    : _syncHealthDataUseCase = syncHealthDataUseCase,
      super(const HealthSyncState()) {
    on<HealthSyncRequested>(_onHealthSyncRequested);
    on<HealthSyncReset>(_onHealthSyncReset);
    on<HealthConnectInstallRequested>(_onHealthConnectInstallRequested);
  }

  final SyncHealthDataUseCase _syncHealthDataUseCase;

  Future<void> _onHealthSyncRequested(
    HealthSyncRequested event,
    Emitter<HealthSyncState> emit,
  ) async {
    if (state.status == HealthSyncStatus.loading) {
      return;
    }

    emit(
      state.copyWith(
        status: HealthSyncStatus.loading,
        clearError: true,
        requiresHealthConnectInstall: false,
        diagnostics: const [],
      ),
    );

    try {
      final metrics = await _syncHealthDataUseCase(
        endTime: event.endTime,
        lookback: event.lookback,
      );
      final diagnostics = await _syncHealthDataUseCase.getLastDiagnostics();

      emit(
        state.copyWith(
          status: HealthSyncStatus.success,
          metrics: metrics,
          diagnostics: diagnostics,
          syncedAt: DateTime.now(),
          clearError: true,
        ),
      );
    } on HealthConnectUnavailableFailure catch (failure) {
      emit(
        state.copyWith(
          status: HealthSyncStatus.failure,
          errorMessage: failure.message,
          requiresHealthConnectInstall: true,
        ),
      );
    } on HealthFailure catch (failure) {
      emit(
        state.copyWith(
          status: HealthSyncStatus.failure,
          errorMessage: failure.message,
          requiresHealthConnectInstall: false,
        ),
      );
    } catch (error) {
      emit(
        state.copyWith(
          status: HealthSyncStatus.failure,
          errorMessage: 'Terjadi error tidak terduga: $error',
          requiresHealthConnectInstall: false,
        ),
      );
    }
  }

  Future<void> _onHealthConnectInstallRequested(
    HealthConnectInstallRequested event,
    Emitter<HealthSyncState> emit,
  ) async {
    try {
      await _syncHealthDataUseCase.promptInstallHealthConnect();
      emit(
        state.copyWith(
          status: HealthSyncStatus.failure,
          errorMessage:
              'Membuka Play Store untuk instalasi Google Health Connect. Setelah terpasang, kembali dan tekan Sinkronisasi.',
          requiresHealthConnectInstall: true,
        ),
      );
    } on HealthFailure catch (failure) {
      emit(
        state.copyWith(
          status: HealthSyncStatus.failure,
          errorMessage: failure.message,
          requiresHealthConnectInstall: true,
        ),
      );
    } catch (error) {
      emit(
        state.copyWith(
          status: HealthSyncStatus.failure,
          errorMessage: 'Gagal memulai instalasi Health Connect: $error',
          requiresHealthConnectInstall: true,
        ),
      );
    }
  }

  void _onHealthSyncReset(
    HealthSyncReset event,
    Emitter<HealthSyncState> emit,
  ) {
    emit(const HealthSyncState());
  }
}
