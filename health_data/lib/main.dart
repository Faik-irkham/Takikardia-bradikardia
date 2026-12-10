import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'src/app.dart';
import 'src/core/background/background_sync_service.dart';
import 'src/core/background/notification_service.dart';
import 'src/core/config/supabase_config.dart';
import 'src/data/services/supabase_sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Inisialisasi Supabase
  await Supabase.initialize(
    url: SupabaseConfig.supabaseUrl,
    publishableKey: SupabaseConfig.supabaseAnonKey,
  );

  // Login anonymous agar bisa langsung upload data
  try {
    await SupabaseSyncService.instance.loginAnonymously();
  } catch (error) {
    debugPrint('[Main] Login anonymous gagal: $error');
    // Lanjut saja, nanti retry saat upload
  }

  // Notifikasi lokal (untuk foreground + background warning).
  await NotificationService.instance.initialize();

  // Daftarkan periodic task Workmanager agar sync tetap berjalan di latar
  // belakang (minimum ~15 menit di Android, sesuai batas OS).
  await BackgroundSyncService.instance.initialize();

  runApp(const HealthDataApp());
}
