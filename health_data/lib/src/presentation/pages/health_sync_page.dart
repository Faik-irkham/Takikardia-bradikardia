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

class _WarningCard extends StatelessWidget {
  const _WarningCard({required this.warning});

  final ArrhythmiaWarningEntity warning;

  @override
  Widget build(BuildContext context) {
    final warningColor = _warningColor(warning.level);
    final warningIcon = _warningIcon(warning.level);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: warningColor, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: warningColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(warningIcon, color: warningColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Peringatan Dini Jantung',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Colors.grey[700],
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      warning.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: warningColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (warning.categories.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: warning.categories
                  .map(
                    (category) => _CategoryChip(
                      category: category,
                      accentColor: warningColor,
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            warning.message,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Colors.grey[900],
              fontWeight: FontWeight.w500,
            ),
          ),
          if (warning.reasons.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: warning.reasons
                  .take(3)
                  .map(
                    (reason) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        reason,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Colors.grey[800],
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Jika Anda merasakan pusing, nyeri dada, sesak, atau lemas, hentikan aktivitas dan cari bantuan medis.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: Colors.grey[800]),
          ),
        ],
      ),
    );
  }

  Color _warningColor(ArrhythmiaWarningLevel level) {
    return switch (level) {
      ArrhythmiaWarningLevel.none => const Color(0xFF2E7D32),
      ArrhythmiaWarningLevel.low => const Color(0xFF00695C),
      ArrhythmiaWarningLevel.elevated => const Color(0xFFE65100),
      ArrhythmiaWarningLevel.high => const Color(0xFFBF360C),
      ArrhythmiaWarningLevel.critical => const Color(0xFFB71C1C),
    };
  }

  IconData _warningIcon(ArrhythmiaWarningLevel level) {
    return switch (level) {
      ArrhythmiaWarningLevel.none => Icons.check_circle,
      ArrhythmiaWarningLevel.low => Icons.monitor_heart_outlined,
      ArrhythmiaWarningLevel.elevated => Icons.warning_amber_outlined,
      ArrhythmiaWarningLevel.high => Icons.report_problem_outlined,
      ArrhythmiaWarningLevel.critical => Icons.emergency,
    };
  }
}

/// Kartu kecil yang menunjukkan status auto-sync beserta mode aktifnya
/// (foreground vs background). Ikut rebuild saat lifecycle aplikasi berubah.
class _AutoSyncStatusCard extends StatefulWidget {
  const _AutoSyncStatusCard();

  @override
  State<_AutoSyncStatusCard> createState() => _AutoSyncStatusCardState();
}

class _AutoSyncStatusCardState extends State<_AutoSyncStatusCard>
    with WidgetsBindingObserver {
  AppLifecycleState? _lifecycle;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lifecycle = WidgetsBinding.instance.lifecycleState;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    setState(() => _lifecycle = state);
  }

  @override
  Widget build(BuildContext context) {
    final isForeground = _lifecycle == AppLifecycleState.resumed ||
        _lifecycle == null;
    final label = isForeground
        ? 'Foreground aktif · refresh tiap 1 menit'
        : 'Background aktif · refresh tiap 5 menit (Workmanager)';
    final detail = isForeground
        ? 'Saat aplikasi tertutup, Workmanager tetap sync tiap ±15 menit dan '
            'mengirim notifikasi jika ada peringatan.'
        : 'Aplikasi di latar belakang. Notifikasi akan muncul bila ada '
            'peringatan baru.';
    final color = isForeground ? const Color(0xFF2E7D32) : const Color(0xFF37474F);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color, width: 1),
      ),
      child: Row(
        children: [
          Icon(
            isForeground
                ? Icons.flash_on_rounded
                : Icons.cloud_sync_outlined,
            color: color,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: const TextStyle(
                    color: Color(0xFF424242),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Chip kategori klinis (takikardia / bradikardia / aritmia).
class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.category, required this.accentColor});

  final ArrhythmiaWarningCategory category;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accentColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_iconFor(category), size: 14, color: accentColor),
          const SizedBox(width: 6),
          Text(
            categoryLabel(category),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: accentColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  IconData _iconFor(ArrhythmiaWarningCategory category) {
    return switch (category) {
      ArrhythmiaWarningCategory.tachycardia => Icons.trending_up,
      ArrhythmiaWarningCategory.bradycardia => Icons.trending_down,
      ArrhythmiaWarningCategory.arrhythmia => Icons.shuffle,
    };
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: statusColor, width: 1.5),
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
                      if (state.isLiveModeEnabled) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.green.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Text(
                            'Live aktif · refresh tiap 1 menit',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: Colors.green[800],
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ],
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
                  color: const Color(0xFF4A148C),
                ),
                _StatCard(
                  icon: Icons.emoji_events,
                  label: 'Target',
                  value: '8',
                  color: const Color(0xFF2E7D32),
                ),
                _StatCard(
                  icon: Icons.data_usage,
                  label: 'Total Data',
                  value: state.metrics.length.toString(),
                  color: const Color(0xFF00695C),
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
                  color: const Color(0xFFF5F5F5),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFBDBDBD)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.schedule, size: 16, color: Color(0xFF424242)),
                    const SizedBox(width: 8),
                    Text(
                      'Terakhir sinkron: ${DateFormat('dd MMM HH:mm').format(state.syncedAt!)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF212121),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            if (state.status == HealthSyncStatus.success &&
                state.errorMessage != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.orange.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber,
                      size: 16,
                      color: Colors.orange[700],
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.errorMessage!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.orange[900],
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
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
      HealthSyncStatus.initial => const Color(0xFF616161),
      HealthSyncStatus.loading => const Color(0xFFE65100),
      HealthSyncStatus.success => const Color(0xFF2E7D32),
      HealthSyncStatus.failure => const Color(0xFFC62828),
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color, width: 1),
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
              style: const TextStyle(
                color: Color(0xFF424242),
                fontSize: 11,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _DiagnosticsGrid extends StatelessWidget {
  const _DiagnosticsGrid({required this.diagnostics, required this.metrics});

  final List<HealthSensorDiagnosticEntity> diagnostics;
  final List<HealthMetricEntity> metrics;

  @override
  Widget build(BuildContext context) {
    final isCompactWidth = MediaQuery.sizeOf(context).width < 380;
    final diagnosticsByType = {
      for (final diagnostic in diagnostics) diagnostic.type: diagnostic,
    };
    final latestByType = <HealthMetricType, DateTime>{};
    for (final metric in metrics) {
      final previous = latestByType[metric.type];
      if (previous == null || metric.timestamp.isAfter(previous)) {
        latestByType[metric.type] = metric.timestamp;
      }
    }

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: isCompactWidth ? 1.26 : 1.38,
      children: HealthMetricType.values.map((type) {
        final diagnostic =
            diagnosticsByType[type] ??
            HealthSensorDiagnosticEntity(
              type: type,
              permissionGranted: false,
              rows24h: 0,
              rowsFallback: 0,
            );

        return _SensorCard(
          diagnostic: diagnostic,
          lastUpdatedAt: latestByType[type],
        );
      }).toList(),
    );
  }
}

class _SensorCard extends StatelessWidget {
  const _SensorCard({required this.diagnostic, this.lastUpdatedAt});

  final HealthSensorDiagnosticEntity diagnostic;
  final DateTime? lastUpdatedAt;

  @override
  Widget build(BuildContext context) {
    final sensorColor = _sensorColor(diagnostic.type);
    final sensorIcon = _sensorIcon(diagnostic.type);
    final sensorLabel = _sensorLabel(diagnostic.type);
    final hasData = diagnostic.rows24h > 0 || diagnostic.rowsFallback > 0;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: sensorColor,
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
                    color: sensorColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: sensorColor.withValues(alpha: 0.4)),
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
                          color: const Color(0xFF212121),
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
                              ? const Color(0xFF2E7D32).withValues(alpha: 0.15)
                              : const Color(0xFFC62828).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: diagnostic.permissionGranted
                                ? const Color(0xFF2E7D32)
                                : const Color(0xFFC62828),
                            width: 0.5,
                          ),
                        ),
                        child: Text(
                          diagnostic.permissionGranted ? '✓ ON' : '✗ OFF',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: diagnostic.permissionGranted
                                    ? const Color(0xFF2E7D32)
                                    : const Color(0xFFC62828),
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

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                _lastUpdatedLabel(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: const Color(0xFF424242),
                  fontWeight: FontWeight.w600,
                  fontSize: 8.5,
                ),
              ),
            ),

            // Status Indicator
            if (!hasData)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFE65100).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFFE65100), width: 0.5),
                ),
                child: Text(
                  'Belum ada data',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFE65100),
                    fontWeight: FontWeight.w600,
                    fontSize: 8.5,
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
      HealthMetricType.activeCalories => const Color(0xFFE65100),
      HealthMetricType.bloodPressure => const Color(0xFFC2185B),
      HealthMetricType.bodyTemperature => const Color(0xFFC62828),
      HealthMetricType.distance => const Color(0xFF00695C),
      HealthMetricType.heartRate => const Color(0xFF2E7D32),
      HealthMetricType.oxygenSaturation => const Color(0xFF283593),
      HealthMetricType.sleep => const Color(0xFF4A148C),
      HealthMetricType.steps => const Color(0xFF1565C0),
    };
  }

  String _lastUpdatedLabel() {
    if (lastUpdatedAt == null) {
      return 'Update: belum ada payload';
    }

    final now = DateTime.now();
    final diff = now.difference(lastUpdatedAt!);
    final relative = diff.inMinutes < 1
        ? 'baru saja'
        : diff.inMinutes < 60
        ? '${diff.inMinutes}m lalu'
        : diff.inHours < 24
        ? '${diff.inHours}j lalu'
        : '${diff.inDays}h lalu';

    return 'Update: ${DateFormat('HH:mm').format(lastUpdatedAt!)} ($relative)';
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
          style: const TextStyle(
            color: Color(0xFF424242),
            fontSize: 9,
            fontWeight: FontWeight.w600,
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
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF1565C0).withValues(alpha: 0.12),
              border: Border.all(color: const Color(0xFF1565C0), width: 2),
            ),
            child: const Center(
              child: SizedBox(
                width: 40,
                height: 40,
                child: CircularProgressIndicator(
                  strokeWidth: 4,
                  color: Color(0xFF1565C0),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Mengambil Data Kesehatan',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: const Color(0xFF212121),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Mohon tunggu, kami sedang sinkronisasi data dari perangkat Anda...',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF424242)),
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
                  color: const Color(0xFFC62828).withValues(alpha: 0.1),
                  border: Border.all(color: const Color(0xFFC62828), width: 2),
                ),
                child: const Icon(
                  Icons.error_outline,
                  size: 44,
                  color: Color(0xFFC62828),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Sinkronisasi Gagal',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFFC62828),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFC62828)),
                ),
                child: Text(
                  errorMessage ??
                      'Terjadi kesalahan saat sinkronisasi data kesehatan.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF212121),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              if (requiresInstall)
                FilledButton.icon(
                  onPressed: onInstallTap,
                  icon: const Icon(Icons.download),
                  label: const Text('Install Health Connect'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF1565C0),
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
                color: const Color(0xFF1565C0).withValues(alpha: 0.1),
                border: Border.all(color: const Color(0xFF1565C0), width: 2),
              ),
              child: const Icon(
                Icons.health_and_safety_outlined,
                size: 44,
                color: Color(0xFF1565C0),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Belum Ada Data',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: const Color(0xFF212121),
              ),
            ),
            const SizedBox(height: 12),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                'Tekan tombol "Sinkron" di atas untuk mengambil data kesehatan dari perangkat Anda.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF424242)),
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
    final grouped = <HealthMetricType, List<HealthMetricEntity>>{};
    for (final metric in metrics) {
      grouped
          .putIfAbsent(metric.type, () => <HealthMetricEntity>[])
          .add(metric);
    }

    final entries = grouped.entries.toList(growable: false)
      ..sort((a, b) => a.key.index.compareTo(b.key.index));

    return Column(
      children: [
        for (final entry in entries) ...[
          _buildChartCard(
            context: context,
            type: entry.key,
            dataPoints: entry.value,
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _buildChartCard({
    required BuildContext context,
    required HealthMetricType type,
    required List<HealthMetricEntity> dataPoints,
  }) {
    final sortedPoints = [...dataPoints]
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final sampledPoints = _sampleSeries(sortedPoints);
    final latest = sortedPoints.last;
    final metricColor = _color(type);
    final metricLabel = _label(type);
    final metricIcon = _icon(type);

    final minValue = sampledPoints.map((point) => point.value).reduce(math.min);
    final maxValue = sampledPoints.map((point) => point.value).reduce(math.max);
    final yPadding = _yPadding(minValue, maxValue);
    final minY = minValue - yPadding;
    final maxY = maxValue + yPadding;

    final spots = <FlSpot>[
      for (var index = 0; index < sampledPoints.length; index++)
        FlSpot(index.toDouble(), sampledPoints[index].value),
    ];

    final centerIndex = sampledPoints.length ~/ 2;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: metricColor, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: metricColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(metricIcon, color: metricColor, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        metricLabel,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Latest: ${_formatValue(latest.value, type)}${_getUnit(type)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: metricColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 180,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: (spots.length - 1).toDouble(),
                  minY: minY,
                  maxY: maxY,
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: _leftAxisInterval(minY, maxY),
                    getDrawingHorizontalLine: (value) {
                      return FlLine(
                        color: metricColor.withValues(alpha: 0.18),
                        strokeWidth: 1,
                      );
                    },
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 26,
                        interval: _bottomAxisInterval(sampledPoints.length),
                        getTitlesWidget: (value, meta) {
                          final pointIndex = value.round();
                          if (pointIndex < 0 ||
                              pointIndex >= sampledPoints.length) {
                            return const SizedBox.shrink();
                          }

                          final shouldShow =
                              pointIndex == 0 ||
                              pointIndex == centerIndex ||
                              pointIndex == sampledPoints.length - 1;
                          if (!shouldShow) {
                            return const SizedBox.shrink();
                          }

                          return SideTitleWidget(
                            axisSide: meta.axisSide,
                            child: Text(
                              DateFormat(
                                'HH:mm',
                              ).format(sampledPoints[pointIndex].timestamp),
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    fontSize: 10,
                                    color: Colors.grey[600],
                                  ),
                            ),
                          );
                        },
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 42,
                        interval: _leftAxisInterval(minY, maxY),
                        getTitlesWidget: (value, meta) {
                          return SideTitleWidget(
                            axisSide: meta.axisSide,
                            child: Text(
                              _compactAxisValue(value, type),
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    fontSize: 10,
                                    color: Colors.grey[700],
                                  ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  lineTouchData: LineTouchData(
                    enabled: true,
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipItems: (touchedSpots) {
                        return touchedSpots.map((spot) {
                          final pointIndex = spot.x.round().clamp(
                            0,
                            sampledPoints.length - 1,
                          );
                          final point = sampledPoints[pointIndex];
                          return LineTooltipItem(
                            '${DateFormat('dd MMM HH:mm').format(point.timestamp)}\n${_formatValue(point.value, type)}${_getUnit(type)}',
                            const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          );
                        }).toList();
                      },
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: spots,
                      isCurved: spots.length > 2,
                      color: metricColor,
                      barWidth: 3,
                      isStrokeCapRound: true,
                      dotData: FlDotData(show: spots.length <= 12),
                      belowBarData: BarAreaData(
                        show: true,
                        color: metricColor.withValues(alpha: 0.12),
                      ),
                    ),
                  ],
                ),
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _metaChip(
                  context: context,
                  label: 'Min',
                  value: '${_formatValue(minValue, type)}${_getUnit(type)}',
                  color: metricColor,
                ),
                _metaChip(
                  context: context,
                  label: 'Maks',
                  value: '${_formatValue(maxValue, type)}${_getUnit(type)}',
                  color: metricColor,
                ),
                _metaChip(
                  context: context,
                  label: 'Titik Data',
                  value: sampledPoints.length.toString(),
                  color: metricColor,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Rentang: ${DateFormat('dd MMM HH:mm').format(sortedPoints.first.timestamp)} - ${DateFormat('dd MMM HH:mm').format(sortedPoints.last.timestamp)} • source dominan: ${_dominantSource(sortedPoints)}',
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: Colors.grey[700]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metaChip({
    required BuildContext context,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        '$label: $value',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  List<HealthMetricEntity> _sampleSeries(List<HealthMetricEntity> points) {
    const maxPoints = 48;
    if (points.length <= maxPoints) {
      return points;
    }

    final sampled = <HealthMetricEntity>[];
    final seenIndexes = <int>{};
    final lastIndex = points.length - 1;

    for (var i = 0; i < maxPoints; i++) {
      final index = (i * lastIndex / (maxPoints - 1)).round();
      if (seenIndexes.add(index)) {
        sampled.add(points[index]);
      }
    }

    return sampled;
  }

  double _yPadding(double minValue, double maxValue) {
    final span = (maxValue - minValue).abs();
    if (span == 0) {
      return (maxValue.abs() * 0.1).clamp(1.0, 10.0);
    }

    return (span * 0.2).clamp(0.5, 20.0);
  }

  double _leftAxisInterval(double minY, double maxY) {
    final span = (maxY - minY).abs();
    if (span <= 5) {
      return 1;
    }
    if (span <= 20) {
      return 2;
    }
    if (span <= 50) {
      return 5;
    }

    return 10;
  }

  double _bottomAxisInterval(int length) {
    if (length <= 2) {
      return 1;
    }
    return (length - 1) / 2;
  }

  String _compactAxisValue(double value, HealthMetricType type) {
    return _formatValue(value, type);
  }

  String _formatValue(double value, HealthMetricType type) {
    final digits = switch (type) {
      HealthMetricType.activeCalories => 1,
      HealthMetricType.bloodPressure => 0,
      HealthMetricType.bodyTemperature => 1,
      HealthMetricType.distance => 0,
      HealthMetricType.heartRate => 0,
      HealthMetricType.oxygenSaturation => 1,
      HealthMetricType.sleep => 0,
      HealthMetricType.steps => 0,
    };
    return value.toStringAsFixed(digits);
  }

  String _dominantSource(List<HealthMetricEntity> points) {
    final sourceCount = <String, int>{};
    for (final point in points) {
      sourceCount[point.source] = (sourceCount[point.source] ?? 0) + 1;
    }

    if (sourceCount.isEmpty) {
      return 'unknown';
    }

    return sourceCount.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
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
      HealthMetricType.activeCalories => const Color(0xFFE65100),
      HealthMetricType.bloodPressure => const Color(0xFFC2185B),
      HealthMetricType.bodyTemperature => const Color(0xFFC62828),
      HealthMetricType.distance => const Color(0xFF00695C),
      HealthMetricType.heartRate => const Color(0xFF2E7D32),
      HealthMetricType.oxygenSaturation => const Color(0xFF283593),
      HealthMetricType.sleep => const Color(0xFF4A148C),
      HealthMetricType.steps => const Color(0xFF1565C0),
    };
  }
}
