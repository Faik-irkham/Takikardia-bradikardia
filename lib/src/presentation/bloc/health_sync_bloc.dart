import 'dart:async';
import 'dart:collection';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/error/health_failures.dart';
import '../../domain/services/arrhythmia_warning_assessor.dart';
import '../../domain/usecases/sync_health_data_usecase.dart';
import 'health_sync_event.dart';
import 'health_sync_state.dart';

class HealthSyncBloc extends Bloc<HealthSyncEvent, HealthSyncState> {
  HealthSyncBloc({required SyncHealthDataUseCase syncHealthDataUseCase})
    : _syncHealthDataUseCase = syncHealthDataUseCase,
      _warningAssessor = const ArrhythmiaWarningAssessor(),
      super(const HealthSyncState()) {
    on<HealthSyncRequested>(_onHealthSyncRequested);
    on<HealthSyncReset>(_onHealthSyncReset);
    on<HealthConnectInstallRequested>(_onHealthConnectInstallRequested);
    on<HealthLiveModeToggled>(_onHealthLiveModeToggled);
  }

  final SyncHealthDataUseCase _syncHealthDataUseCase;
  final ArrhythmiaWarningAssessor _warningAssessor;
  Timer? _liveRefreshTimer;

  static const Duration _liveRefreshInterval = Duration(seconds: 15);
  static const Duration _liveRefreshLookback = Duration(minutes: 5);
  static const Duration _liveSeedLookback = Duration(hours: 24);

  @override
  Future<void> close() {
    _stopLiveRefreshTimer();
    return super.close();
  }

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
        diagnostics: event.backgroundRefresh ? state.diagnostics : const [],
      ),
    );

    try {
      final fetchedMetrics = await _syncHealthDataUseCase(
        endTime: event.endTime,
        lookback: event.lookback,
      );
      final diagnostics = await _syncHealthDataUseCase.getLastDiagnostics();

      final metrics = event.backgroundRefresh
          ? _mergeMetrics(state.metrics, fetchedMetrics)
          : fetchedMetrics;

      if (event.backgroundRefresh &&
          metrics.isEmpty &&
          state.metrics.isNotEmpty) {
        emit(
          state.copyWith(
            status: HealthSyncStatus.success,
            metrics: state.metrics,
            diagnostics: diagnostics.isEmpty ? state.diagnostics : diagnostics,
            errorMessage:
                'Snapshot live saat ini kosong. Menampilkan data valid terakhir.',
            arrhythmiaWarning: _warningAssessor.assess(state.metrics),
            syncedAt: DateTime.now(),
            isLiveModeEnabled: state.isLiveModeEnabled,
          ),
        );
        return;
      }

      emit(
        state.copyWith(
          status: HealthSyncStatus.success,
          metrics: metrics,
          diagnostics: diagnostics,
          arrhythmiaWarning: _warningAssessor.assess(metrics),
          syncedAt: DateTime.now(),
          clearError: true,
          isLiveModeEnabled: state.isLiveModeEnabled,
        ),
      );
    } on HealthConnectUnavailableFailure catch (failure) {
      if (event.backgroundRefresh && state.metrics.isNotEmpty) {
        emit(
          state.copyWith(
            status: HealthSyncStatus.success,
            errorMessage: failure.message,
            arrhythmiaWarning: _warningAssessor.assess(state.metrics),
            isLiveModeEnabled: state.isLiveModeEnabled,
          ),
        );
        return;
      }

      emit(
        state.copyWith(
          status: HealthSyncStatus.failure,
          errorMessage: failure.message,
          requiresHealthConnectInstall: true,
          arrhythmiaWarning: _warningAssessor.assess(state.metrics),
          isLiveModeEnabled: state.isLiveModeEnabled,
        ),
      );
    } on HealthFailure catch (failure) {
      if (event.backgroundRefresh && state.metrics.isNotEmpty) {
        emit(
          state.copyWith(
            status: HealthSyncStatus.success,
            errorMessage: failure.message,
            arrhythmiaWarning: _warningAssessor.assess(state.metrics),
            isLiveModeEnabled: state.isLiveModeEnabled,
          ),
        );
        return;
      }

      emit(
        state.copyWith(
          status: HealthSyncStatus.failure,
          errorMessage: failure.message,
          requiresHealthConnectInstall: false,
          arrhythmiaWarning: _warningAssessor.assess(state.metrics),
          isLiveModeEnabled: state.isLiveModeEnabled,
        ),
      );
    } catch (error) {
      if (event.backgroundRefresh && state.metrics.isNotEmpty) {
        emit(
          state.copyWith(
            status: HealthSyncStatus.success,
            errorMessage: 'Gagal refresh realtime: $error',
            arrhythmiaWarning: _warningAssessor.assess(state.metrics),
            isLiveModeEnabled: state.isLiveModeEnabled,
          ),
        );
        return;
      }

      emit(
        state.copyWith(
          status: HealthSyncStatus.failure,
          errorMessage: 'Terjadi error tidak terduga: $error',
          requiresHealthConnectInstall: false,
          arrhythmiaWarning: _warningAssessor.assess(state.metrics),
          isLiveModeEnabled: state.isLiveModeEnabled,
        ),
      );
    }
  }

  Future<void> _onHealthLiveModeToggled(
    HealthLiveModeToggled event,
    Emitter<HealthSyncState> emit,
  ) async {
    if (event.enabled) {
      if (state.isLiveModeEnabled) {
        return;
      }

      emit(state.copyWith(isLiveModeEnabled: true, clearError: true));
      _startLiveRefreshTimer();

      add(
        const HealthSyncRequested(
          lookback: _liveSeedLookback,
          backgroundRefresh: true,
        ),
      );
      return;
    }

    if (!state.isLiveModeEnabled) {
      return;
    }

    _stopLiveRefreshTimer();
    emit(
      state.copyWith(
        isLiveModeEnabled: false,
        clearError: true,
        arrhythmiaWarning: _warningAssessor.assess(state.metrics),
      ),
    );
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
    _stopLiveRefreshTimer();
    emit(const HealthSyncState());
  }

  void _startLiveRefreshTimer() {
    _liveRefreshTimer?.cancel();
    _liveRefreshTimer = Timer.periodic(_liveRefreshInterval, (_) {
      if (!state.isLiveModeEnabled ||
          state.status == HealthSyncStatus.loading) {
        return;
      }

      add(
        const HealthSyncRequested(
          lookback: _liveRefreshLookback,
          backgroundRefresh: true,
        ),
      );
    });
  }

  void _stopLiveRefreshTimer() {
    _liveRefreshTimer?.cancel();
    _liveRefreshTimer = null;
  }

  List<T> _mergeMetrics<T extends Object>(List<T> existing, List<T> incoming) {
    if (existing.isEmpty) {
      return incoming;
    }

    if (incoming.isEmpty) {
      return existing;
    }

    final merged = LinkedHashSet<T>.of(existing)..addAll(incoming);
    return merged.toList(growable: false);
  }
}
