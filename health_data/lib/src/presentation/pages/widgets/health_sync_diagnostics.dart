part of '../health_sync_page.dart';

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


