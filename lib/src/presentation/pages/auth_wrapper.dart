import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/repositories/health_repository_impl.dart';
import '../../data/services/supabase_sync_service.dart';
import '../../domain/usecases/sync_health_data_usecase.dart';
import '../bloc/health_sync_bloc.dart';
import 'health_sync_page.dart';
import 'login_page.dart';

/// Widget root yang mendengarkan perubahan sesi Supabase dan
/// menampilkan halaman yang sesuai secara otomatis.
///
/// - Belum login  → [LoginPage]
/// - Sudah login  → [HealthSyncPage] (dengan BLoC yang sudah di-inject)
class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        // Tampilkan loading saat stream belum emit pertama kali.
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final session = snapshot.data?.session
            ?? Supabase.instance.client.auth.currentSession;

        if (session == null) {
          return const LoginPage();
        }

        // User sudah login — buat BLoC dan tampilkan halaman utama.
        return BlocProvider(
          create: (_) => HealthSyncBloc(
            syncHealthDataUseCase: SyncHealthDataUseCase(
              HealthRepositoryImpl(),
            ),
            supabaseSyncService: SupabaseSyncService(),
          ),
          child: const HealthSyncPage(),
        );
      },
    );
  }
}
