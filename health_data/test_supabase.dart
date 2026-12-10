import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'lib/src/core/config/supabase_config.dart';
import 'lib/src/data/services/supabase_sync_service.dart';

/// Script untuk test koneksi Supabase
///
/// Jalankan dengan: flutter run -t test_supabase.dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  print('=== Test Koneksi Supabase ===\n');

  try {
    // 1. Inisialisasi Supabase
    print('1. Inisialisasi Supabase...');
    await Supabase.initialize(
      url: SupabaseConfig.supabaseUrl,
      publishableKey: SupabaseConfig.supabaseAnonKey,
    );
    print('   ✓ Supabase initialized\n');

    // 2. Login anonymous
    print('2. Login anonymous...');
    await SupabaseSyncService.instance.loginAnonymously();
    final userId = Supabase.instance.client.auth.currentUser?.id;
    print('   ✓ Login berhasil');
    print('   User ID: $userId\n');

    // 3. Test koneksi ke database
    print('3. Test koneksi ke database...');
    final connected = await SupabaseSyncService.instance.testConnection();
    if (connected) {
      print('   ✓ Koneksi ke Supabase berhasil!\n');
    } else {
      print('   ✗ Koneksi gagal\n');
    }

    // 4. Cek tabel yang ada
    print('4. Cek tabel...');
    try {
      await Supabase.instance.client.from('health_metrics').select('id').limit(1);
      print('   ✓ Tabel health_metrics OK');
    } catch (e) {
      print('   ✗ Tabel health_metrics: $e');
    }

    try {
      await Supabase.instance.client.from('arrhythmia_warnings').select('id').limit(1);
      print('   ✓ Tabel arrhythmia_warnings OK');
    } catch (e) {
      print('   ✗ Tabel arrhythmia_warnings: $e');
    }

    try {
      await Supabase.instance.client.from('sync_sessions').select('id').limit(1);
      print('   ✓ Tabel sync_sessions OK');
    } catch (e) {
      print('   ✗ Tabel sync_sessions: $e');
    }

    try {
      await Supabase.instance.client.from('sensor_diagnostics').select('id').limit(1);
      print('   ✓ Tabel sensor_diagnostics OK');
    } catch (e) {
      print('   ✗ Tabel sensor_diagnostics: $e');
    }

    print('\n=== Test Selesai ===');
    print('Jika semua OK, aplikasi siap dijalankan!');

  } catch (error, stack) {
    print('\n✗ ERROR: $error');
    print('Stack: $stack');
  }
}
