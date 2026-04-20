import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../domain/entities/health_metric_entity.dart';
import '../../domain/entities/health_sensor_diagnostic_entity.dart';
import '../bloc/health_sync_bloc.dart';
import '../bloc/health_sync_event.dart';
import '../bloc/health_sync_state.dart';

class HealthSyncPage extends StatelessWidget {
  const HealthSyncPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Colors.blue[600]!, Colors.purple[600]!],
            ),
          ),
        ),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Health Sync',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              'Data Sinkronisasi Kesehatan',
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: Colors.white70),
            ),
          ],
        ),
        centerTitle: false,
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.blue[50]!, Colors.purple[50]!],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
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

                  // Content Section
                  BlocBuilder<HealthSyncBloc, HealthSyncState>(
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

                      if (state.metrics.isEmpty &&
                          state.status == HealthSyncStatus.success) {
                        return _EmptyState();
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (state.diagnostics.isNotEmpty) ...[
                            Text(
                              'Status Sensor',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 12),
                            _DataListView(metrics: state.metrics),
                          ] else
                            _EmptyState(),
                        ],
                      );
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
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: FilledButton.icon(
            onPressed: () {
              context.read<HealthSyncBloc>().add(const HealthSyncRequested());
            },
            icon: const Icon(Icons.cloud_sync),
            label: const Text('Sinkron'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              backgroundColor: Colors.blue[600],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 1,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.red[400]!, Colors.red[600]!],
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: IconButton(
              onPressed: () {
                context.read<HealthSyncBloc>().add(const HealthSyncReset());
              },
              icon: const Icon(Icons.delete_sweep, color: Colors.white),
              tooltip: 'Bersihkan data',
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.state});

  final HealthSyncState state;

  @override
  Widget build(BuildContext context) {
    final availableTypes = state.metrics.map((metric) => metric.type).toSet();
    final sensorTypeCount = availableTypes.length;

    final statusColor = _statusColor();
    final statusIcon = _statusIcon();
    final statusLabel = _statusLabel();

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            statusColor.withValues(alpha: 0.15),
            statusColor.withValues(alpha: 0.05),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: statusColor.withValues(alpha: 0.3), width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(statusIcon, color: statusColor, size: 24),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Status Sinkronisasi',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: Colors.grey[600],
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      Text(
                        statusLabel,
                        style: Theme.of(context).textTheme.headlineSmall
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
            const SizedBox(height: 24),

            // Stats Grid
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.9,
              children: [
                _StatCard(
                  icon: Icons.sensors,
                  label: 'Sensor Aktif',
                  value: sensorTypeCount.toString(),
                  color: Colors.deepPurple,
                ),
                _StatCard(
                  icon: Icons.emoji_events,
                  label: 'Target',
                  value: '8',
                  color: Colors.green,
                ),
                _StatCard(
                  icon: Icons.data_usage,
                  label: 'Total Data',
                  value: state.metrics.length.toString(),
                  color: Colors.teal,
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Last Sync Time
            if (state.syncedAt != null)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.schedule, size: 16, color: Colors.grey[600]),
                    const SizedBox(width: 8),
                    Text(
                      'Terakhir sinkron: ${DateFormat('dd MMM HH:mm').format(state.syncedAt!)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.grey[700],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _statusLabel() {
    return switch (state.status) {
      HealthSyncStatus.initial => 'Siap Disinkron',
      HealthSyncStatus.loading => 'Sedang Sinkron...',
      HealthSyncStatus.success => 'Sinkron Berhasil ✓',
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

class _StatCard extends StatelessWidget {
  const _StatCard({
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
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: 0.15),
            color.withValues(alpha: 0.05),
          ],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 6),
            Text(
              value,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: Colors.grey[600]),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _DiagnosticsGrid extends StatelessWidget {
  const _DiagnosticsGrid({required this.diagnostics});

  final List<HealthSensorDiagnosticEntity> diagnostics;

  @override
  Widget build(BuildContext context) {
    final diagnosticsByType = {
      for (final diagnostic in diagnostics) diagnostic.type: diagnostic,
    };

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.6,
      children: HealthMetricType.values.map((type) {
        final diagnostic =
            diagnosticsByType[type] ??
            HealthSensorDiagnosticEntity(
              type: type,
              permissionGranted: false,
              rows24h: 0,
              rowsFallback: 0,
            );

        return _SensorCard(diagnostic: diagnostic);
      }).toList(),
    );
  }
}

class _SensorCard extends StatelessWidget {
  const _SensorCard({required this.diagnostic});

  final HealthSensorDiagnosticEntity diagnostic;

  @override
  Widget build(BuildContext context) {
    final sensorColor = _sensorColor(diagnostic.type);
    final sensorIcon = _sensorIcon(diagnostic.type);
    final sensorLabel = _sensorLabel(diagnostic.type);
    final hasData = diagnostic.rows24h > 0 || diagnostic.rowsFallback > 0;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            sensorColor.withValues(alpha: 0.15),
            sensorColor.withValues(alpha: 0.05),
          ],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: sensorColor.withValues(alpha: 0.2),
          width: 1.5,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: sensorColor.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(sensorIcon, color: sensorColor, size: 18),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sensorLabel,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: Colors.grey[800],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Container(
                        margin: const EdgeInsets.only(top: 2),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: diagnostic.permissionGranted
                              ? Colors.green.withValues(alpha: 0.2)
                              : Colors.red.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          diagnostic.permissionGranted ? '✓ ON' : '✗ OFF',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: diagnostic.permissionGranted
                                    ? Colors.green[700]
                                    : Colors.red[700],
                                fontWeight: FontWeight.bold,
                                fontSize: 10,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // Data Stats
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _StatBadge(
                  label: '24h',
                  value: diagnostic.rows24h.toString(),
                  color: sensorColor,
                ),
                _StatBadge(
                  label: '30d',
                  value: diagnostic.rowsFallback.toString(),
                  color: sensorColor,
                ),
              ],
            ),

            // Status Indicator
            if (!hasData)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'Belum ada data',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Colors.orange[700],
                    fontWeight: FontWeight.w500,
                    fontSize: 9,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _sensorLabel(HealthMetricType type) {
    return switch (type) {
      HealthMetricType.activeCalories => 'Kalori Aktif',
      HealthMetricType.bloodPressure => 'Tekanan Darah',
      HealthMetricType.bodyTemperature => 'Suhu Tubuh',
      HealthMetricType.distance => 'Jarak',
      HealthMetricType.heartRate => 'Detak Jantung',
      HealthMetricType.oxygenSaturation => 'Saturasi Oksigen',
      HealthMetricType.sleep => 'Tidur',
      HealthMetricType.steps => 'Langkah',
    };
  }

  IconData _sensorIcon(HealthMetricType type) {
    return switch (type) {
      HealthMetricType.activeCalories => Icons.local_fire_department,
      HealthMetricType.bloodPressure => Icons.monitor_heart,
      HealthMetricType.bodyTemperature => Icons.thermostat,
      HealthMetricType.distance => Icons.social_distance,
      HealthMetricType.heartRate => Icons.favorite,
      HealthMetricType.oxygenSaturation => Icons.bubble_chart,
      HealthMetricType.sleep => Icons.bedtime,
      HealthMetricType.steps => Icons.directions_walk,
    };
  }

  Color _sensorColor(HealthMetricType type) {
    return switch (type) {
      HealthMetricType.activeCalories => Colors.orange,
      HealthMetricType.bloodPressure => Colors.pink,
      HealthMetricType.bodyTemperature => Colors.red,
      HealthMetricType.distance => Colors.teal,
      HealthMetricType.heartRate => Colors.green,
      HealthMetricType.oxygenSaturation => Colors.indigo,
      HealthMetricType.sleep => Colors.deepPurple,
      HealthMetricType.steps => Colors.blue,
    };
  }
}

class _StatBadge extends StatelessWidget {
  const _StatBadge({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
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
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Colors.grey[600],
            fontSize: 9,
          ),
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
          Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [Colors.blue[400]!, Colors.purple[400]!],
                  ),
                ),
              ),
              const SizedBox(
                width: 80,
                height: 80,
                child: CircularProgressIndicator(
                  strokeWidth: 4,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            'Mengambil Data Kesehatan',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Mohon tunggu, kami sedang sinkronisasi data dari perangkat Anda...',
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
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.red.withValues(alpha: 0.15),
                ),
                child: Icon(
                  Icons.error_outline,
                  size: 44,
                  color: Colors.red[500],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Sinkronisasi Gagal',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.red[700],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
                ),
                child: Text(
                  errorMessage ??
                      'Terjadi kesalahan saat sinkronisasi data kesehatan.',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: Colors.red[700]),
                ),
              ),
              const SizedBox(height: 24),
              if (requiresInstall)
                FilledButton.icon(
                  onPressed: onInstallTap,
                  icon: const Icon(Icons.download),
                  label: const Text('Install Health Connect'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.blue[600],
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.blue.withValues(alpha: 0.15),
              ),
              child: Icon(
                Icons.health_and_safety_outlined,
                size: 44,
                color: Colors.blue[600],
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Belum Ada Data',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                'Tekan tombol "Sinkron" di atas untuk mengambil data kesehatan dari perangkat Anda.',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
              ),
            ),
          ],
        ),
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
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemBuilder: (context, index) {
        final metric = metrics[index];
        final metricColor = _color(metric.type);
        final metricIcon = _icon(metric.type);
        final metricLabel = _label(metric.type);

        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  metricColor.withValues(alpha: 0.12),
                  metricColor.withValues(alpha: 0.04),
                ],
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: metricColor.withValues(alpha: 0.25),
                width: 1,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  // Icon Container
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: metricColor.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(metricIcon, color: metricColor, size: 24),
                  ),
                  const SizedBox(width: 16),

                  // Content
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          metricLabel,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: Colors.grey[600],
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        const SizedBox(height: 6),
                        RichText(
                          text: TextSpan(
                            children: [
                              TextSpan(
                                text: metric.value.toStringAsFixed(2),
                                style: Theme.of(context).textTheme.headlineSmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: metricColor,
                                    ),
                              ),
                              TextSpan(
                                text: _getUnit(metric.type),
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: metricColor.withValues(alpha: 0.7),
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Info Badges
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: metricColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          DateFormat('HH:mm:ss').format(metric.timestamp),
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: metricColor,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: metricColor.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          metric.source,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: metricColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 10,
                              ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  String _getUnit(HealthMetricType type) {
    return switch (type) {
      HealthMetricType.activeCalories => ' kcal',
      HealthMetricType.bloodPressure => ' mmHg',
      HealthMetricType.bodyTemperature => ' °C',
      HealthMetricType.distance => ' m',
      HealthMetricType.heartRate => ' bpm',
      HealthMetricType.oxygenSaturation => ' %',
      HealthMetricType.sleep => ' min',
      HealthMetricType.steps => '',
    };
  }

  String _label(HealthMetricType type) {
    return switch (type) {
      HealthMetricType.activeCalories => 'Kalori Aktif',
      HealthMetricType.bloodPressure => 'Tekanan Darah',
      HealthMetricType.bodyTemperature => 'Suhu Tubuh',
      HealthMetricType.distance => 'Jarak Tempuh',
      HealthMetricType.heartRate => 'Detak Jantung',
      HealthMetricType.oxygenSaturation => 'Saturasi Oksigen',
      HealthMetricType.sleep => 'Durasi Tidur',
      HealthMetricType.steps => 'Langkah',
    };
  }

  IconData _icon(HealthMetricType type) {
    return switch (type) {
      HealthMetricType.activeCalories => Icons.local_fire_department,
      HealthMetricType.bloodPressure => Icons.monitor_heart,
      HealthMetricType.bodyTemperature => Icons.thermostat,
      HealthMetricType.distance => Icons.social_distance,
      HealthMetricType.heartRate => Icons.favorite,
      HealthMetricType.oxygenSaturation => Icons.bubble_chart,
      HealthMetricType.sleep => Icons.bedtime,
      HealthMetricType.steps => Icons.directions_walk,
    };
  }

  Color _color(HealthMetricType type) {
    return switch (type) {
      HealthMetricType.activeCalories => Colors.orange,
      HealthMetricType.bloodPressure => Colors.pink,
      HealthMetricType.bodyTemperature => Colors.red,
      HealthMetricType.distance => Colors.teal,
      HealthMetricType.heartRate => Colors.green,
      HealthMetricType.oxygenSaturation => Colors.indigo,
      HealthMetricType.sleep => Colors.deepPurple,
      HealthMetricType.steps => Colors.blue,
    };
  }
}
