import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workmanager/workmanager.dart';

import '../../data/repositories/health_repository_impl.dart';
import '../../data/services/supabase_sync_service.dart';
import '../../domain/services/arrhythmia_warning_assessor.dart';
import '../../domain/usecases/sync_health_data_usecase.dart';
import '../config/supabase_config.dart';
import 'notification_service.dart';

/// Nama task periodik yang berjalan di background.
const String kBackgroundSyncTaskName = 'health_data.background_sync';

/// Nama task one-off (opsional, untuk testing manual).
const String kBackgroundSyncOneOffTaskName = 'health_data.background_sync_once';

/// Key SharedPreferences untuk menyimpan level warning terakhir yang
/// dinotifikasi, agar tidak spam notifikasi saat level tidak berubah.
const String _kLastNotifiedLevelKey = 'bg_last_notified_level';
const String _kLastNotifiedCategoriesKey = 'bg_last_notified_categories';

/// Entry point Workmanager — HARUS top-level function dengan anotasi
/// [pragma] agar tidak di-strip oleh tree shaker.
@pragma('vm:entry-point')
void backgroundSyncCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    debugPrint('[BackgroundSync] Task dimulai: $task');
    try {
      WidgetsFlutterBinding.ensureInitialized();

      // Inisialisasi Supabase di isolate background.
      await Supabase.initialize(
        url: SupabaseConfig.url,
        anonKey: SupabaseConfig.anonKey,
      );

      // Inisialisasi notifikasi lokal. Jangan minta permission dari
      // background isolate — Activity Context tidak tersedia di sini.
      await NotificationService.instance.initialize(requestPermission: false);

      // Siapkan dependency: pakai implementasi yang sudah ada.
      final repo = HealthRepositoryImpl();
      final syncUseCase = SyncHealthDataUseCase(repo);
      final supabaseService = SupabaseSyncService();
      const assessor = ArrhythmiaWarningAssessor();

      // Fetch data terbaru (window 1 jam — cukup untuk menangkap
      // perubahan terbaru tanpa memakan kuota Health Connect).
      final metrics = await syncUseCase(lookback: const Duration(hours: 1));
      if (metrics.isEmpty) {
        debugPrint('[BackgroundSync] Tidak ada metrik baru, selesai.');
        return true;
      }

      final diagnostics = await syncUseCase.getLastDiagnostics();
      final warning = assessor.assess(metrics);

      // Upload ke Supabase (fire-and-forget).
      try {
        final sessionId = await supabaseService.startSyncSession(
          lookbackHours: 1,
        );
        await Future.wait([
          supabaseService.uploadMetrics(metrics),
          supabaseService.uploadArrhythmiaWarning(warning),
          supabaseService.uploadDiagnostics(
            diagnostics: diagnostics,
            syncSessionId: sessionId,
          ),
        ]);
        if (sessionId != null) {
          await supabaseService.completeSyncSession(
            sessionId: sessionId,
            metricsCount: metrics.length,
          );
        }
      } catch (error) {
        debugPrint('[BackgroundSync] Upload Supabase gagal: $error');
      }

      // Tampilkan notifikasi hanya jika ada perubahan warning.
      if (warning.hasAlert) {
        final prefs = await SharedPreferences.getInstance();
        final lastLevel = prefs.getString(_kLastNotifiedLevelKey);
        final lastCats = prefs.getStringList(_kLastNotifiedCategoriesKey) ??
            const <String>[];
        final currentCats = warning.categories.map((c) => c.name).toList()
          ..sort();
        final isSameLevel = lastLevel == warning.level.name;
        final isSameCats =
            lastCats.length == currentCats.length &&
            List.generate(
              lastCats.length,
              (i) => lastCats[i] == currentCats[i],
            ).every((b) => b);

        if (!isSameLevel || !isSameCats) {
          await NotificationService.instance.showWarningNotification(warning);
          await prefs.setString(_kLastNotifiedLevelKey, warning.level.name);
          await prefs.setStringList(
            _kLastNotifiedCategoriesKey,
            currentCats,
          );
          debugPrint('[BackgroundSync] Notifikasi warning dikirim.');
        } else {
          debugPrint(
            '[BackgroundSync] Warning sama seperti sebelumnya, skip notif.',
          );
        }
      } else {
        // Reset state notif saat warning hilang, sehingga warning berikutnya
        // selalu memicu notifikasi.
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_kLastNotifiedLevelKey);
        await prefs.remove(_kLastNotifiedCategoriesKey);
      }

      debugPrint('[BackgroundSync] Task selesai dengan sukses.');
      return true;
    } catch (error, stack) {
      debugPrint('[BackgroundSync] ERROR: $error');
      debugPrint('[BackgroundSync] STACK: $stack');
      // Kembalikan false agar WorkManager retry dengan backoff.
      return false;
    }
  });
}

/// Wrapper untuk mengelola siklus hidup Workmanager.
class BackgroundSyncService {
  BackgroundSyncService._();

  static final BackgroundSyncService instance = BackgroundSyncService._();

  /// Interval minimum yang diizinkan Android adalah 15 menit. Untuk iOS,
  /// sistem memutuskan kapan BGAppRefreshTask benar-benar dijalankan.
  static const Duration _backgroundInterval = Duration(minutes: 15);

  bool _initialized = false;

  /// Inisialisasi Workmanager dan daftarkan periodic task.
  ///
  /// Dipanggil sekali dari `main()` setelah Supabase siap.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    await Workmanager().initialize(backgroundSyncCallbackDispatcher);

    // Android: registerPeriodicTask minimum 15 menit. Constraint
    // NetworkType.connected agar hanya jalan saat ada internet.
    await Workmanager().registerPeriodicTask(
      kBackgroundSyncTaskName, // unique name
      kBackgroundSyncTaskName, // task name
      frequency: _backgroundInterval,
      initialDelay: const Duration(minutes: 1),
      constraints: Constraints(
        networkType: NetworkType.connected,
        requiresBatteryNotLow: false,
        requiresCharging: false,
      ),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 1),
    );

    debugPrint('[BackgroundSyncService] Registered periodic task');
  }

  /// Jalankan task sekali secara manual (berguna untuk tombol uji).
  Future<void> runOnce() async {
    await Workmanager().registerOneOffTask(
      '${kBackgroundSyncOneOffTaskName}_${DateTime.now().millisecondsSinceEpoch}',
      kBackgroundSyncTaskName,
      initialDelay: const Duration(seconds: 1),
      constraints: Constraints(networkType: NetworkType.connected),
    );
    debugPrint('[BackgroundSyncService] One-off task dijadwalkan');
  }

  /// Hentikan semua task (untuk logout atau debugging).
  Future<void> cancelAll() async {
    await Workmanager().cancelAll();
    debugPrint('[BackgroundSyncService] All tasks cancelled');
  }
}
