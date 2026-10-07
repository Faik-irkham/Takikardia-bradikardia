part of '../warning_latency_page.dart';

class _LastSampleCard extends StatelessWidget {
  const _LastSampleCard({required this.sample});

  final WarningLatencySampleEntity? sample;

  @override
  Widget build(BuildContext context) {
    final s = sample;
    if (s == null) {
      return const SizedBox.shrink();
    }
    return Card(
      elevation: 2,
      color: const Color(0xFFF1F8E9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFF2E7D32), width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.bolt, color: Color(0xFF2E7D32)),
                SizedBox(width: 8),
                Text(
                  'Sampel Terbaru',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1B5E20),
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _StatRow(
              label: 'Tipe pemicu',
              value: _metricTypeLabel(s.triggerMetricType),
              icon: Icons.sensors,
            ),
            _StatRow(
              label: 'Nilai pemicu',
              value: _formatMetricValue(s.triggerMetricType, s.triggerMetricValue),
              icon: Icons.speed,
            ),
            _StatRow(
              label: 'Level warning',
              value: _levelLabel(s.warningLevel),
              icon: Icons.warning_amber_outlined,
            ),
            const SizedBox(height: 8),
            if (s.warningCategories.isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: s.warningCategories
                    .map(
                      (c) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _categoryColor(c).withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: _categoryColor(c).withValues(alpha: 0.6),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _categoryIcon(c),
                              size: 12,
                              color: _categoryColor(c),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              categoryLabel(c),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: _categoryColor(c),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(growable: false),
              ),
            const Divider(height: 20),
            _StatRow(
              label: 'OEM → Health Connect',
              value: _formatSeconds(
                s.oemToHealthConnectLatency.inMilliseconds / 1000.0,
              ),
              icon: Icons.sync,
            ),
            _StatRow(
              label: 'Health Connect → App',
              value: '${s.healthConnectToAppLatency.inMilliseconds} ms',
              icon: Icons.phone_android,
            ),
            _StatRow(
              label: 'End-to-end',
              value: _formatSeconds(
                s.endToEndLatency.inMilliseconds / 1000.0,
              ),
              icon: Icons.timer,
            ),
          ],
        ),
      ),
    );
  }
}

class _SamplesList extends StatelessWidget {
  const _SamplesList({required this.samples});

  final List<WarningLatencySampleEntity> samples;

  @override
  Widget build(BuildContext context) {
    if (samples.isEmpty) return const SizedBox.shrink();
    return Card(
      elevation: 2,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFBDBDBD)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Riwayat Sampel',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: Color(0xFF212121),
              ),
            ),
            const SizedBox(height: 8),
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: samples.length,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final s = samples[index];
                return _SampleTile(index: samples.length - index, sample: s);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SampleTile extends StatelessWidget {
  const _SampleTile({required this.index, required this.sample});

  final int index;
  final WarningLatencySampleEntity sample;

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd MMM HH:mm:ss');
    final e2e = sample.endToEndLatency;
    return ExpansionTile(
      leading: CircleAvatar(
        backgroundColor: _levelColor(sample.warningLevel).withAlpha(40),
        child: Text(
          '$index',
          style: TextStyle(
            color: _levelColor(sample.warningLevel),
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      title: Text(
        '${_formatDuration(e2e)} · ${_levelLabel(sample.warningLevel)}',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_metricTypeLabel(sample.triggerMetricType)}'
            ' · ${_formatMetricValue(sample.triggerMetricType, sample.triggerMetricValue)}'
            ' · ${fmt.format(sample.warningDisplayedAt)}',
          ),
          if (sample.warningCategories.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: sample.warningCategories
                  .map(
                    (c) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: _categoryColor(c).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        categoryLabel(c),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: _categoryColor(c),
                        ),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
        ],
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      children: [
        _DetailRow(
          label: 'Timestamp pemicu (Health Connect)',
          value: fmt.format(sample.triggerMetricTimestamp),
        ),
        _DetailRow(
          label: 'Fetch selesai',
          value: fmt.format(sample.fetchCompletedAt),
        ),
        _DetailRow(
          label: 'Warning tampil',
          value: fmt.format(sample.warningDisplayedAt),
        ),
        const SizedBox(height: 4),
        _DetailRow(
          label: 'Kategori',
          value: sample.categoriesLabel,
        ),
        _DetailRow(
          label: 'OEM → Health Connect',
          value: _formatDuration(sample.oemToHealthConnectLatency),
        ),
        _DetailRow(
          label: 'Health Connect → App',
          value: '${sample.healthConnectToAppLatency.inMilliseconds} ms',
        ),
        _DetailRow(
          label: 'End-to-end',
          value: _formatDuration(sample.endToEndLatency),
          emphasize: true,
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 180,
            child: Text(
              label,
              style: const TextStyle(color: Color(0xFF424242)),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: emphasize ? FontWeight.bold : FontWeight.w600,
                color: emphasize ? const Color(0xFF1A237E) : const Color(0xFF212121),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Formatter helpers ───────────────────────────────────────────────────────

String _formatSeconds(double seconds) {
  if (seconds < 1) return '${(seconds * 1000).toStringAsFixed(0)} ms';
  if (seconds < 60) return '${seconds.toStringAsFixed(2)} s';
  final m = seconds ~/ 60;
  final rem = seconds - m * 60;
  return '${m}m ${rem.toStringAsFixed(1)}s';
}

String _formatMs(double ms) => '${ms.toStringAsFixed(0)} ms';

String _formatDuration(Duration d) {
  final ms = d.inMilliseconds;
  if (ms < 1000) return '$ms ms';
  final seconds = ms / 1000.0;
  if (seconds < 60) return '${seconds.toStringAsFixed(2)} s';
  final m = d.inMinutes;
  final remSec = (ms - m * 60000) / 1000.0;
  return '${m}m ${remSec.toStringAsFixed(1)}s';
}

String _metricTypeLabel(HealthMetricType type) {
  return switch (type) {
    HealthMetricType.heartRate => 'Detak Jantung',
    HealthMetricType.oxygenSaturation => 'SpO2',
    HealthMetricType.bodyTemperature => 'Suhu Tubuh',
    HealthMetricType.bloodPressure => 'Tekanan Darah',
    HealthMetricType.activeCalories => 'Kalori Aktif',
    HealthMetricType.distance => 'Jarak',
    HealthMetricType.sleep => 'Tidur',
    HealthMetricType.steps => 'Langkah',
  };
}

String _formatMetricValue(HealthMetricType type, double value) {
  return switch (type) {
    HealthMetricType.heartRate => '${value.toStringAsFixed(0)} bpm',
    HealthMetricType.oxygenSaturation => '${value.toStringAsFixed(0)}%',
    HealthMetricType.bodyTemperature => '${value.toStringAsFixed(1)}°C',
    _ => value.toStringAsFixed(1),
  };
}

String _levelLabel(ArrhythmiaWarningLevel level) {
  return switch (level) {
    ArrhythmiaWarningLevel.none => 'Tidak ada',
    ArrhythmiaWarningLevel.low => 'Rendah',
    ArrhythmiaWarningLevel.elevated => 'Waspada',
    ArrhythmiaWarningLevel.high => 'Tinggi',
    ArrhythmiaWarningLevel.critical => 'Kritis',
  };
}

Color _levelColor(ArrhythmiaWarningLevel level) {
  return switch (level) {
    ArrhythmiaWarningLevel.none => const Color(0xFF2E7D32),
    ArrhythmiaWarningLevel.low => const Color(0xFF00695C),
    ArrhythmiaWarningLevel.elevated => const Color(0xFFE65100),
    ArrhythmiaWarningLevel.high => const Color(0xFFBF360C),
    ArrhythmiaWarningLevel.critical => const Color(0xFFB71C1C),
  };
}

