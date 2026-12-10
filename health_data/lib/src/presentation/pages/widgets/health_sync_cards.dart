part of '../health_sync_page.dart';

// dart:async di-import via part of health_sync_page.dart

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
    final isForeground =
        _lifecycle == AppLifecycleState.resumed || _lifecycle == null;
    final label = isForeground
        ? 'Foreground aktif · refresh tiap 5 menit'
        : 'Background aktif · refresh tiap 5 menit (Workmanager)';
    final detail = isForeground
        ? 'Saat aplikasi tertutup, Workmanager tetap sync tiap ±15 menit dan '
              'mengirim notifikasi jika ada peringatan.'
        : 'Aplikasi di latar belakang. Notifikasi akan muncul bila ada '
              'peringatan baru.';
    final color = isForeground
        ? const Color(0xFF2E7D32)
        : const Color(0xFF37474F);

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
            isForeground ? Icons.flash_on_rounded : Icons.cloud_sync_outlined,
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
        color: Color(0XFF000000),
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

            // Last Sync Time - dengan relative time yang auto-update
            if (state.syncedAt != null)
              _LastSyncIndicator(syncedAt: state.syncedAt!),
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

/// Widget untuk menampilkan "Last sync: X minutes ago" yang auto-update.
class _LastSyncIndicator extends StatefulWidget {
  const _LastSyncIndicator({required this.syncedAt});

  final DateTime syncedAt;

  @override
  State<_LastSyncIndicator> createState() => _LastSyncIndicatorState();
}

class _LastSyncIndicatorState extends State<_LastSyncIndicator> {
  late Timer _timer;

  @override
  void initState() {
    super.initState();
    // Update setiap 10 detik untuk menampilkan "X minutes ago" yang akurat
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final diff = now.difference(widget.syncedAt);

    String timeAgo;
    if (diff.inSeconds < 60) {
      timeAgo = 'baru saja';
    } else if (diff.inMinutes < 60) {
      timeAgo = '${diff.inMinutes} menit yang lalu';
    } else if (diff.inHours < 24) {
      timeAgo = '${diff.inHours} jam yang lalu';
    } else {
      timeAgo = '${diff.inDays} hari yang lalu';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F5F5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFBDBDBD)),
      ),
      child: Row(
        children: [
          const Icon(Icons.schedule, size: 16, color: Color(0xFF424242)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Terakhir sinkron: $timeAgo',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: const Color(0xFF212121),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            DateFormat('HH:mm').format(widget.syncedAt),
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: const Color(0xFF757575)),
          ),
        ],
      ),
    );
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
              style: const TextStyle(color: Color(0xFF424242), fontSize: 11),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
