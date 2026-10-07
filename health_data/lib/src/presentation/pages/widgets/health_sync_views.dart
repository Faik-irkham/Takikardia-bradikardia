part of '../health_sync_page.dart';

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

