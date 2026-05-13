import 'dart:async';
import 'dart:collection';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/background/notification_service.dart';
import '../../core/error/health_failures.dart';
import '../../data/services/local_cache_service.dart';
import '../../data/services/supabase_sync_service.dart';
import '../../data/services/warning_latency_tracker.dart';
import '../../domain/entities/arrhythmia_warning_entity.dart';
import '../../domain/entities/health_metric_entity.dart';
import '../../domain/entities/health_sensor_diagnostic_entity.dart';
import '../../domain/services/arrhythmia_warning_assessor.dart';
import '../../domain/usecases/sync_health_data_usecase.dart';
import 'health_sync_event.dart';
import 'health_sync_state.dart';

class HealthSyncBloc extends Bloc<HealthSyncEvent, HealthSyncState> with WidgetsBindingObserver {
  HealthSyncBloc({
    required SyncHealthDataUseCase syncHealthDataUseCase,
    required SupabaseSyncService supabaseSyncService,
    WarningLatencyTracker? warningLatencyTracker,
  }) : _syncHealthDataUseCase = syncHealthDataUseCase,
       _supabaseSyncService = supabaseSyncService,
       _warningLatencyTracker = warningLatencyTracker ?? WarningLatencyTracker(),
       _warningAssessor = const ArrhythmiaWarningAssessor(),
       super(const HealthSyncState()) {
    on<HealthSyncRequested>(_onHealthSyncRequested);
    on<HealthSyncReset>(_onHealthSyncReset);
    on<HealthConnectInstallRequested>(_onHealthConnectInstallRequested);
    on<HealthLiveModeToggled>(_onHealthLiveModeToggled);
    on<HealthCacheLoaded>(_onCacheLoaded);

    WidgetsBinding.instance.addObserver(this);
    _startAutoRefreshTimer();

    // Muat cache lokal terlebih dahulu, lalu fetch data terbaru.
    _loadCachedData();
  }

  final SyncHealthDataUseCase _syncHealthDataUseCase;
  final SupabaseSyncService _supabaseSyncService;
  final WarningLatencyTracker _warningLatencyTracker;
  final ArrhythmiaWarningAssessor _warningAssessor;
  Timer? _liveRefreshTimer;
  int _consecutiveRateLimitErrors = 0;
  bool _isAppInForeground = true;

  // State untuk dedup notifikasi lokal saat foreground.
  ArrhythmiaWarningLevel _lastNotifiedLevel = ArrhythmiaWarningLevel.none;
  Set<ArrhythmiaWarningCategory> _lastNotifiedCategories =
      const <ArrhythmiaWarningCategory>{};

  /// Akses ke tracker latensi warning untuk monitoring dan pengujian.
  WarningLatencyTracker get warningLatencyTracker => _warningLatencyTracker;

  /// Apakah aplikasi sedang di foreground. Berguna agar UI bisa menampilkan
  /// indikator mode auto-refresh (1 menit foreground, 5 menit background).
  bool get isAppInForeground => _isAppInForeground;

  /// Muat data dari cache lokal, lalu trigger fetch data terbaru.
  Future<void> _loadCachedData() async {
    // Muat sampel latensi dari cache.
    await _warningLatencyTracker.loadFromCache();

    // Muat metrik dari cache.
    final cachedMetrics = await LocalCacheService.instance.loadMetrics();
    final lastSyncAt = await LocalCacheService.instance.loadLastSyncAt();

    if (cachedMetrics.isNotEmpty) {
      add(HealthCacheLoaded(
        metrics: cachedMetrics,
        syncedAt: lastSyncAt,
      ));
    }

    // Selalu fetch data terbaru setelah cache dimuat.
    add(const HealthSyncRequested(lookback: _autoSeedLookback));
  }

  void _onCacheLoaded(
    HealthCacheLoaded event,
    Emitter<HealthSyncState> emit,
  ) {
    // Hanya tampilkan cache jika belum ada data (belum selesai fetch).
    if (state.metrics.isEmpty) {
      final warning = _warningAssessor.assess(event.metrics);
      emit(state.copyWith(
        status: HealthSyncStatus.success,
        metrics: event.metrics,
        arrhythmiaWarning: warning,
        syncedAt: event.syncedAt,
        clearError: true,
      ));
    }
  }

  // Sesuai dokumentasi Android Health Connect:
  // "Rate limiting applies to all Health Connect API calls."
  // "Avoid calling Health Connect APIs more frequently than necessary."
  // Foreground: 1 menit untuk monitoring real-time
  // Background: 5 menit untuk efisiensi baterai
  static const int _maxBackoffMultiplier = 4; // Max 4 menit (1m * 4) untuk foreground
  static const Duration _foregroundRefreshInterval = Duration(minutes: 1);
  static const Duration _backgroundRefreshInterval = Duration(minutes: 5);

  static const Duration _autoRefreshLookback = Duration(minutes: 15);
  static const Duration _autoSeedLookback = Duration(days: 7);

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
      // Waktu persis setelah data diterima dari Health Connect.
      final fetchCompletedAt = DateTime.now();
      final diagnostics = await _syncHealthDataUseCase.getLastDiagnostics();

      // Reset rate limit counter jika berhasil
      _consecutiveRateLimitErrors = 0;

      // Jika background refresh dan tidak ada data baru, skip update
      if (event.backgroundRefresh && fetchedMetrics.isEmpty) {
        debugPrint(
          '[HealthSyncBloc] Background refresh: tidak ada data baru, skip update',
        );
        return;
      }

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

      final warning = _warningAssessor.assess(metrics);
      final uiEmittedAt = DateTime.now();

      // Catat sampel latensi untuk setiap fetch: sampel direkam otomatis
      // bila ada metrik baru atau warning berubah. Tidak bergantung pada
      // ada/tidaknya anomali, jadi pengujian tetap menghasilkan data
      // meski subjek sehat.
      _warningLatencyTracker.onFetchCompleted(
        metrics: metrics,
        fetchCompletedAt: fetchCompletedAt,
        uiEmittedAt: uiEmittedAt,
        warning: warning,
      );

      // Pop-out notifikasi lokal saat foreground juga, dengan dedup
      // agar tidak spam setiap polling.
      _maybeShowForegroundNotification(warning);

      emit(
        state.copyWith(
          status: HealthSyncStatus.success,
          metrics: metrics,
          diagnostics: diagnostics,
          arrhythmiaWarning: warning,
          syncedAt: DateTime.now(),
          clearError: true,
          isLiveModeEnabled: state.isLiveModeEnabled,
        ),
      );

      // Simpan metrik ke cache lokal agar tersedia saat app dibuka kembali.
      unawaited(LocalCacheService.instance.saveMetrics(metrics));

      // Upload ke Supabase secara fire-and-forget.
      // Kegagalan upload tidak mengganggu tampilan data lokal.
      _uploadToSupabase(
        fetchedMetrics: fetchedMetrics,
        diagnostics: diagnostics,
        warning: warning,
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
      // Deteksi rate limit error
      final errorMsg = error.toString();
      final isRateLimited = errorMsg.contains('Rate limited') ||
                           errorMsg.contains('quota');

      if (isRateLimited) {
        _consecutiveRateLimitErrors++;
        debugPrint(
          '[HealthSyncBloc] Rate limit terdeteksi (${_consecutiveRateLimitErrors}x), restart timer dengan backoff',
        );
        _startAutoRefreshTimer(); // Restart dengan backoff
      }

      if (event.backgroundRefresh && state.metrics.isNotEmpty) {
        emit(
          state.copyWith(
            status: HealthSyncStatus.success,
            errorMessage: isRateLimited
                ? 'Rate limit tercapai, mengurangi frekuensi refresh...'
                : 'Gagal refresh realtime: $error',
            arrhythmiaWarning: _warningAssessor.assess(state.metrics),
            isLiveModeEnabled: state.isLiveModeEnabled,
          ),
        );
        return;
      }

      emit(
        state.copyWith(
          status: HealthSyncStatus.failure,
          errorMessage: isRateLimited
              ? 'Rate limit tercapai. Silakan tunggu beberapa saat sebelum refresh lagi.'
              : 'Terjadi error tidak terduga: $error',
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
    _warningLatencyTracker.clear();
    unawaited(LocalCacheService.instance.clearAll());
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

    // Sesuai dokumentasi Android: gunakan interval berbeda untuk foreground vs background
    final baseInterval = _isAppInForeground
        ? _foregroundRefreshInterval
        : _backgroundRefreshInterval;

    // Exponential backoff jika ada rate limit error
    final backoffMultiplier = (_consecutiveRateLimitErrors > 0)
        ? (1 << _consecutiveRateLimitErrors).clamp(1, _maxBackoffMultiplier)
        : 1;
    final interval = baseInterval * backoffMultiplier;

    debugPrint(
      '[HealthSyncBloc] Auto-refresh: ${_isAppInForeground ? 'foreground' : 'background'} mode, interval: ${interval.inSeconds}s',
    );
    if (backoffMultiplier > 1) {
      debugPrint(
        '[HealthSyncBloc] Dengan backoff: ${backoffMultiplier}x karena rate limit',
      );
    }

    _liveRefreshTimer = Timer.periodic(interval, (_) {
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    final wasInForeground = _isAppInForeground;
    _isAppInForeground = state == AppLifecycleState.resumed;

    debugPrint(
      '[HealthSyncBloc] App lifecycle: $state (foreground: $_isAppInForeground)',
    );

    // Restart timer dengan interval yang sesuai saat lifecycle berubah
    if (wasInForeground != _isAppInForeground) {
      debugPrint(
        '[HealthSyncBloc] Lifecycle changed, restart timer dengan interval ${_isAppInForeground ? 'foreground' : 'background'}',
      );
      _startAutoRefreshTimer();

      // Trigger immediate refresh saat app kembali ke foreground
      if (_isAppInForeground) {
        debugPrint('[HealthSyncBloc] App resumed, trigger immediate refresh');
        add(
          const HealthSyncRequested(
            lookback: _autoRefreshLookback,
            backgroundRefresh: true,
          ),
        );
      }
    }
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

  /// Tampilkan notifikasi lokal saat foreground hanya bila:
  ///   - ada warning aktif, DAN
  ///   - level/kategori berubah dari warning yang sebelumnya dinotifikasi.
  ///
  /// Dengan begitu pengguna tetap dapat alert meski layar mati atau aplikasi
  /// tertutup via Workmanager, tanpa spam ketika polling foreground terus
  /// menghasilkan warning yang sama.
  void _maybeShowForegroundNotification(ArrhythmiaWarningEntity warning) {
    if (!warning.hasAlert) {
      _lastNotifiedLevel = ArrhythmiaWarningLevel.none;
      _lastNotifiedCategories = const <ArrhythmiaWarningCategory>{};
      return;
    }

    final isSameLevel = warning.level == _lastNotifiedLevel;
    final isSameCats = _setEquals(warning.categories, _lastNotifiedCategories);
    if (isSameLevel && isSameCats) {
      return;
    }

    _lastNotifiedLevel = warning.level;
    _lastNotifiedCategories = Set.unmodifiable(warning.categories);

    // Fire-and-forget: notifikasi tidak boleh memblokir update UI.
    unawaited(
      NotificationService.instance.showWarningNotification(warning),
    );
  }

  bool _setEquals(Set<Object?> a, Set<Object?> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final item in a) {
      if (!b.contains(item)) return false;
    }
    return true;
  }

  @override
  Future<void> close() {
    WidgetsBinding.instance.removeObserver(this);
    _stopAutoRefreshTimer();
    _warningLatencyTracker.dispose();
    return super.close();
  }
}
