import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'src/app.dart';
import 'src/core/background/background_sync_service.dart';
import 'src/core/background/notification_service.dart';
import 'src/core/config/supabase_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: SupabaseConfig.url,
    anonKey: SupabaseConfig.anonKey,
  );

  // Notifikasi lokal (untuk foreground + background warning).
  await NotificationService.instance.initialize();

  // Daftarkan periodic task Workmanager agar sync tetap berjalan di latar
  // belakang (minimum ~15 menit di Android, sesuai batas OS).
  await BackgroundSyncService.instance.initialize();

  runApp(const HealthDataApp());
}
