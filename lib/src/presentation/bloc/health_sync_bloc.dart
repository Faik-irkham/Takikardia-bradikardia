import 'dart:async';
import 'dart:collection';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/error/health_failures.dart';
import '../../data/services/supabase_sync_service.dart';
import '../../domain/entities/arrhythmia_warning_entity.dart';
import '../../domain/entities/health_metric_entity.dart';
import '../../domain/entities/health_sensor_diagnostic_entity.dart';
import '../../domain/services/arrhythmia_warning_assessor.dart';
import '../../domain/usecases/sync_health_data_usecase.dart';
import 'health_sync_event.dart';
import 'health_sync_state.dart';

class HealthSyncBloc extends Bloc<HealthSyncEvent, HealthSyncState> {
  HealthSyncBloc({
    required SyncHealthDataUseCase syncHealthDataUseCase,
    required SupabaseSyncService supabaseSyncService,
  }) : _syncHealthDataUseCase = syncHealthDataUseCase,
       _supabaseSyncService = supabaseSyncService,
       _warningAssessor = const ArrhythmiaWarningAssessor(),
       super(const HealthSyncState()) {
    on<HealthSyncRequested>(_onHealthSyncRequested);
    on<HealthSyncReset>(_onHealthSyncReset);
    on<HealthConnectInstallRequested>(_onHealthConnectInstallRequested);
    on<HealthLiveModeToggled>(_onHealthLiveModeToggled);

    _startAutoRefreshTimer();
    add(const HealthSyncRequested(lookback: _autoSeedLookback));
  }

  final SyncHealthDataUseCase _syncHealthDataUseCase;
  final SupabaseSyncService _supabaseSyncService;
  final ArrhythmiaWarningAssessor _warningAssessor;
  Timer? _liveRefreshTimer;

  static const Duration _autoRefreshInterval = Duration(seconds: 15);
  static const Duration _autoRefreshLookback = Duration(minutes: 15);
  static const Duration _autoSeedLookback = Duration(hours: 24);

  Future<void> _onHealthSyncRequested(
    HealthSyncRequested event,
    Emitter<HealthSyncState> emit,
  ) async {
    if (state.status == HealthSyncStatus.loading) {
      return;
    }

    if (!event.backgroundRefresh) {
      emit(
        state.copyWith(
          status: HealthSyncStatus.loading,
          clearError: true,
          requiresHealthConnectInstall: false,
          diagnostics: const [],
        ),
      );
    }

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

      // Upload ke Supabase secara fire-and-forget.
      // Kegagalan upload tidak mengganggu tampilan data lokal.
      _uploadToSupabase(
        fetchedMetrics: fetchedMetrics,
        diagnostics: diagnostics,
        warning: _warningAssessor.assess(metrics),
        lookbackHours: event.lookback.inHours,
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
    // Auto refresh is always on; this event is kept for backward compatibility.
    emit(state.copyWith(clearError: true));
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
    add(const HealthSyncRequested(lookback: _autoSeedLookback));
  }

  /// Upload hasil sync ke Supabase secara fire-and-forget.
  ///
  /// Dipanggil setelah emit success agar UI tidak menunggu proses upload.
  /// Error diabaikan dengan diam — tidak ada retry, tidak ada notifikasi ke UI.
  Future<void> _uploadToSupabase({
    required List<HealthMetricEntity> fetchedMetrics,
    required List<HealthSensorDiagnosticEntity> diagnostics,
    required ArrhythmiaWarningEntity warning,
    required int lookbackHours,
  }) async {
    try {
      final sessionId = await _supabaseSyncService.startSyncSession(
        lookbackHours: lookbackHours,
      );

      await Future.wait([
        _supabaseSyncService.uploadMetrics(fetchedMetrics),
        _supabaseSyncService.uploadArrhythmiaWarning(warning),
        _supabaseSyncService.uploadDiagnostics(
          diagnostics: diagnostics,
          syncSessionId: sessionId,
        ),
      ]);

      if (sessionId != null) {
        await _supabaseSyncService.completeSyncSession(
          sessionId: sessionId,
          metricsCount: fetchedMetrics.length,
        );
      }
    } catch (_) {
      // Upload gagal tidak mempengaruhi state lokal.
    }
  }

  void _startAutoRefreshTimer() {
    _liveRefreshTimer?.cancel();
    _liveRefreshTimer = Timer.periodic(_autoRefreshInterval, (_) {
      if (state.status == HealthSyncStatus.loading) {
        return;
      }

      add(
        const HealthSyncRequested(
          lookback: _autoRefreshLookback,
          backgroundRefresh: true,
        ),
      );
    });
  }

  void _stopAutoRefreshTimer() {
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

  @override
  Future<void> close() {
    _stopAutoRefreshTimer();
    return super.close();
  }
}
