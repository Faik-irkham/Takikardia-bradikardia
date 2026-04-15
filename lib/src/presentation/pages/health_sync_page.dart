import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../domain/entities/health_metric_entity.dart';
import '../bloc/health_sync_bloc.dart';
import '../bloc/health_sync_event.dart';
import '../bloc/health_sync_state.dart';

class HealthSyncPage extends StatelessWidget {
  const HealthSyncPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Human Digital Twin'),
            Text('Health Data Synchronization', style: TextStyle(fontSize: 12)),
          ],
        ),
        elevation: 4,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Action Buttons
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        context.read<HealthSyncBloc>().add(
                          const HealthSyncRequested(),
                        );
                      },
                      icon: const Icon(Icons.cloud_sync),
                      label: const Text('Sync 24 Jam'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    onPressed: () {
                      context.read<HealthSyncBloc>().add(
                        const HealthSyncReset(),
                      );
                    },
                    icon: const Icon(Icons.delete_sweep),
                    tooltip: 'Bersihkan data',
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Status Card
              BlocBuilder<HealthSyncBloc, HealthSyncState>(
                builder: (context, state) {
                  return _StatusCard(state: state);
                },
              ),
              const SizedBox(height: 16),

              // Data List or Empty/Error State
              Expanded(
                child: BlocBuilder<HealthSyncBloc, HealthSyncState>(
                  builder: (context, state) {
                    if (state.status == HealthSyncStatus.loading) {
                      return _LoadingState();
                    }

                    if (state.status == HealthSyncStatus.failure) {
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

                    if (state.metrics.isEmpty) {
                      return _EmptyState();
                    }

                    return _DataListView(metrics: state.metrics);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.state});

  final HealthSyncState state;

  @override
  Widget build(BuildContext context) {
    final heartRateCount = state.metrics
        .where((metric) => metric.type == HealthMetricType.heartRate)
        .length;
    final stepsCount = state.metrics
        .where((metric) => metric.type == HealthMetricType.steps)
        .length;

    final statusColor = _statusColor();
    final statusIcon = _statusIcon();

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              statusColor.withValues(alpha: 0.1),
              statusColor.withValues(alpha: 0.05),
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(statusIcon, color: statusColor, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Status Sinkronisasi',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        Text(
                          _statusLabel(),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: statusColor,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _StatItem(
                      icon: Icons.favorite,
                      label: 'HR Records',
                      value: heartRateCount.toString(),
                      color: Colors.red,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatItem(
                      icon: Icons.directions_walk,
                      label: 'Step Records',
                      value: stepsCount.toString(),
                      color: Colors.blue,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatItem(
                      icon: Icons.data_usage,
                      label: 'Total',
                      value: state.metrics.length.toString(),
                      color: Colors.teal,
                    ),
                  ),
                ],
              ),
              if (state.syncedAt != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Terakhir sinkron: ${DateFormat('dd MMM HH:mm').format(state.syncedAt!)}',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                'Angka di atas adalah jumlah data records yang tersinkron. Setiap record dapat memiliki nilai berbeda-beda.',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: Colors.grey[500]),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _statusLabel() {
    return switch (state.status) {
      HealthSyncStatus.initial => 'Siap Disinkron',
      HealthSyncStatus.loading => 'Sedang Sinkron...',
      HealthSyncStatus.success => 'Sinkron Berhasil',
      HealthSyncStatus.failure => 'Gagal Sinkron',
    };
  }

  Color _statusColor() {
    return switch (state.status) {
      HealthSyncStatus.initial => Colors.grey,
      HealthSyncStatus.loading => Colors.orange,
      HealthSyncStatus.success => Colors.green,
      HealthSyncStatus.failure => Colors.red,
    };
  }

  IconData _statusIcon() {
    return switch (state.status) {
      HealthSyncStatus.initial => Icons.info_outline,
      HealthSyncStatus.loading => Icons.sync,
      HealthSyncStatus.success => Icons.check_circle,
      HealthSyncStatus.failure => Icons.error_outline,
    };
  }
}

class _StatItem extends StatelessWidget {
  const _StatItem({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: color, size: 24),
        const SizedBox(height: 4),
        Text(
          value,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _LoadingState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 64,
            height: 64,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
          const SizedBox(height: 16),
          Text(
            'Mengambil data kesehatan...',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'Ini mungkin memakan waktu beberapa saat',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }
}

class _FailureState extends StatelessWidget {
  const _FailureState({
    required this.errorMessage,
    required this.requiresInstall,
    required this.onInstallTap,
  });

  final String? errorMessage;
  final bool requiresInstall;
  final VoidCallback onInstallTap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.error_outline,
                size: 56,
                color: Colors.red[400],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Sinkronisasi Gagal',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                errorMessage ?? 'Terjadi kesalahan saat sinkronisasi.',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: Colors.grey[700]),
              ),
            ),
            const SizedBox(height: 20),
            if (requiresInstall)
              FilledButton.icon(
                onPressed: onInstallTap,
                icon: const Icon(Icons.download),
                label: const Text('Install Health Connect'),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.inbox_outlined,
              size: 56,
              color: Colors.grey[400],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Belum Ada Data',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Tekan tombol "Sync 24 Jam" untuk mengambil data\nkesehatan dari perangkat Anda',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }
}

class _DataListView extends StatelessWidget {
  const _DataListView({required this.metrics});

  final List<HealthMetricEntity> metrics;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      itemCount: metrics.length,
      itemBuilder: (context, index) {
        final metric = metrics[index];
        final isHeartRate = metric.type == HealthMetricType.heartRate;
        final metricColor = isHeartRate ? Colors.red : Colors.blue;
        final metricIcon = isHeartRate ? Icons.favorite : Icons.directions_walk;

        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: metricColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(metricIcon, color: metricColor, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _label(metric.type),
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: Colors.grey[600]),
                      ),
                      Text(
                        metric.value.toStringAsFixed(2),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: metricColor,
                            ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      DateFormat('HH:mm:ss').format(metric.timestamp),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    const SizedBox(height: 2),
                    Chip(
                      label: Text(
                        metric.source,
                        style: Theme.of(
                          context,
                        ).textTheme.labelSmall?.copyWith(color: Colors.white),
                      ),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: metricColor.withValues(alpha: 0.6),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _label(HealthMetricType type) {
    return switch (type) {
      HealthMetricType.heartRate => 'Heart Rate (bpm)',
      HealthMetricType.steps => 'Steps (count)',
    };
  }
}
