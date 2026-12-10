import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../domain/entities/arrhythmia_warning_entity.dart';
import '../../domain/entities/health_metric_entity.dart';
import '../../domain/entities/health_sensor_diagnostic_entity.dart';
import '../bloc/health_sync_bloc.dart';
import '../bloc/health_sync_event.dart';
import '../bloc/health_sync_state.dart';
import 'warning_latency_page.dart';

part 'widgets/health_sync_cards.dart';
part 'widgets/health_sync_diagnostics.dart';
part 'widgets/health_sync_views.dart';

class HealthSyncPage extends StatelessWidget {
  const HealthSyncPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Health Sync',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: const Color(0xFF212121),
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              'Data Sinkronisasi Kesehatan',
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: const Color(0xFF757575)),
            ),
          ],
        ),
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: const Color(0xFFE0E0E0), height: 1),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            final completer = Completer<void>();
            context.read<HealthSyncBloc>().add(
              const HealthSyncRequested(lookback: Duration(days: 7)),
            );

            // Tunggu sampai status berubah dari loading
            final subscription = context.read<HealthSyncBloc>().stream.listen((
              state,
            ) {
              if (state.status != HealthSyncStatus.loading &&
                  !completer.isCompleted) {
                completer.complete();
              }
            });

            await completer.future.timeout(
              const Duration(seconds: 30),
              onTimeout: () => subscription.cancel(),
            );
            subscription.cancel();
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildActionButtons(context),
                  const SizedBox(height: 24),

                  // Status Card
                  BlocBuilder<HealthSyncBloc, HealthSyncState>(
                    builder: (context, state) {
                      return _StatusCard(state: state);
                    },
                  ),
                  const SizedBox(height: 24),

                  BlocBuilder<HealthSyncBloc, HealthSyncState>(
                    builder: (context, state) {
                      if (!state.arrhythmiaWarning.hasAlert) {
                        return const SizedBox.shrink();
                      }

                      return _WarningCard(warning: state.arrhythmiaWarning);
                    },
                  ),

                  const SizedBox(height: 24),

                  // Content Section
                  BlocBuilder<HealthSyncBloc, HealthSyncState>(
                    builder: (context, state) {
                      if (state.status == HealthSyncStatus.loading &&
                          state.metrics.isEmpty) {
                        return _LoadingState();
                      }

                      if (state.status == HealthSyncStatus.failure &&
                          state.metrics.isEmpty) {
                        return _FailureState(
                          errorMessage: state.errorMessage,
                          requiresInstall: state.requiresHealthConnectInstall,
                          onInstallTap: () {
                            context.read<HealthSyncBloc>().add(
                              const HealthConnectInstallRequested(),
                            );
                          },
                        );
                      }

                      if (state.status == HealthSyncStatus.loading &&
                          state.metrics.isNotEmpty) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF5F5F5),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFBDBDBD),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Color(0xFF1565C0),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      'Memperbarui data terbaru...',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                            color: const Color(0xFF212121),
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            _buildMetricsContent(context, state),
                          ],
                        );
                      }

                      if (state.metrics.isEmpty &&
                          state.status == HealthSyncStatus.success) {
                        return _EmptyState();
                      }
                      return _buildMetricsContent(context, state);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionButtons(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () {
                  context.read<HealthSyncBloc>().add(const HealthSyncReset());
                },
                icon: const Icon(Icons.delete_sweep, size: 20),
                label: const Text('Bersihkan data'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFC62828),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                onPressed: () {
                  final bloc = context.read<HealthSyncBloc>();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => BlocProvider.value(
                        value: bloc,
                        child: const WarningLatencyPage(),
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.timer_outlined, size: 20),
                label: const Text('Uji Latensi'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1565C0),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const _AutoSyncStatusCard(),
      ],
    );
  }

  Widget _buildMetricsContent(BuildContext context, HealthSyncState state) {
    if (state.diagnostics.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Status Sensor',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          _DiagnosticsGrid(
            diagnostics: state.diagnostics,
            metrics: state.metrics,
          ),
          const SizedBox(height: 20),
          Text(
            'Grafik Tiap Sensor',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          _DataListView(metrics: state.metrics),
        ],
      );
    }

    return _EmptyState();
  }
}
