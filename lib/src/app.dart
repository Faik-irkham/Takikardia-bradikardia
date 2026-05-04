import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'data/repositories/health_repository_impl.dart';
import 'data/services/supabase_sync_service.dart';
import 'domain/usecases/sync_health_data_usecase.dart';
import 'presentation/bloc/health_sync_bloc.dart';
import 'presentation/pages/health_sync_page.dart';

class HealthDataApp extends StatelessWidget {
  const HealthDataApp({super.key});

  @override
  Widget build(BuildContext context) {
    final repository = HealthRepositoryImpl();
    final supabaseSyncService = SupabaseSyncService();

    return MaterialApp(
      title: 'Health Data Sync',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0D9488)),
      ),
      home: BlocProvider(
        create: (_) => HealthSyncBloc(
          syncHealthDataUseCase: SyncHealthDataUseCase(repository),
          supabaseSyncService: supabaseSyncService,
        ),
        child: const HealthSyncPage(),
      ),
    );
  }
}
