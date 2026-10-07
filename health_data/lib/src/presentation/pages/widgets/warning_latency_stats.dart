part of '../warning_latency_page.dart';

class _LatencyBody extends StatefulWidget {
  const _LatencyBody({required this.tracker});

  final WarningLatencyTracker tracker;

  @override
  State<_LatencyBody> createState() => _LatencyBodyState();
}

class _LatencyBodyState extends State<_LatencyBody> {
  @override
  Widget build(BuildContext context) {
    final samples = widget.tracker.samples.reversed.toList(growable: false);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _IntroCard(hasData: samples.isNotEmpty),
          const SizedBox(height: 16),
          _ManualTrialCard(
            tracker: widget.tracker,
            onChanged: () => setState(() {}),
          ),
          const SizedBox(height: 16),
          _ScientificTableCard(
            samples: widget.tracker.manualTrialSamples,
          ),
          const SizedBox(height: 16),
          _SummaryCard(tracker: widget.tracker),
          const SizedBox(height: 16),
          _CategoryStatsCard(tracker: widget.tracker),
          const SizedBox(height: 16),
          _LastSampleCard(sample: widget.tracker.lastSample),
          const SizedBox(height: 16),
          _ActionsRow(tracker: widget.tracker),
          const SizedBox(height: 16),
          _SamplesList(samples: samples),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.tracker});

  final WarningLatencyTracker tracker;

  @override
  Widget build(BuildContext context) {
    final n = tracker.samples.length;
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Ringkasan Statistik',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Color(0xFF212121),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A237E),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '$n sampel',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _StatRow(
              label: 'Rata-rata End-to-End',
              value: _formatSeconds(tracker.averageEndToEndSeconds),
              icon: Icons.show_chart,
            ),
            _StatRow(
              label: 'Min / Maks E2E',
              value:
                  '${_formatSeconds(tracker.minEndToEndSeconds)} / ${_formatSeconds(tracker.maxEndToEndSeconds)}',
              icon: Icons.vertical_align_center,
            ),
            _StatRow(
              label: 'P50 / P95 E2E',
              value:
                  '${_formatSeconds(tracker.endToEndPercentileSeconds(50))} / ${_formatSeconds(tracker.endToEndPercentileSeconds(95))}',
              icon: Icons.stacked_line_chart,
            ),
            const Divider(height: 24),
            _StatRow(
              label: 'Rata-rata OEM → Health Connect',
              value: _formatSeconds(
                tracker.averageOemToHealthConnectSeconds,
              ),
              icon: Icons.sync,
            ),
            _StatRow(
              label: 'Rata-rata Health Connect → Aplikasi',
              value: _formatMs(tracker.averageHealthConnectToAppMs),
              icon: Icons.phone_android,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: const Color(0xFF424242)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Color(0xFF212121)),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: Color(0xFF1A237E),
            ),
          ),
        ],
      ),
    );
  }
}

/// Statistik latensi per kategori klinis.

class _CategoryStatsCard extends StatelessWidget {
  const _CategoryStatsCard({required this.tracker});

  final WarningLatencyTracker tracker;

  @override
  Widget build(BuildContext context) {
    final stats = tracker.allCategoryStats;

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
              'Latensi per Kategori',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: Color(0xFF212121),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Membandingkan waktu deteksi untuk Takikardia, Bradikardia, '
              'dan Aritmia.',
              style: TextStyle(color: Color(0xFF616161), fontSize: 12),
            ),
            const SizedBox(height: 12),
            for (final s in stats) ...[
              _CategoryStatsRow(stats: s),
              if (s != stats.last) const Divider(height: 20),
            ],
          ],
        ),
      ),
    );
  }
}

class _CategoryStatsRow extends StatelessWidget {
  const _CategoryStatsRow({required this.stats});

  final CategoryLatencyStats stats;

  @override
  Widget build(BuildContext context) {
    final accent = _categoryColor(stats.category);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: accent.withValues(alpha: 0.5)),
          ),
          child: Icon(
            _categoryIcon(stats.category),
            color: accent,
            size: 20,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      categoryLabel(stats.category),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: accent,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF424242),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${stats.sampleCount} sampel',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (stats.isEmpty)
                const Text(
                  'Belum ada sampel untuk kategori ini.',
                  style: TextStyle(
                    color: Color(0xFF616161),
                    fontStyle: FontStyle.italic,
                    fontSize: 12,
                  ),
                )
              else
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    _miniStat('Rata²', _formatSeconds(stats.averageSeconds)),
                    _miniStat('Median', _formatSeconds(stats.medianSeconds)),
                    _miniStat(
                      'Min / Maks',
                      '${_formatSeconds(stats.minSeconds)} / ${_formatSeconds(stats.maxSeconds)}',
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _miniStat(String label, String value) {
    return RichText(
      text: TextSpan(
        children: [
          TextSpan(
            text: '$label: ',
            style: const TextStyle(color: Color(0xFF616161), fontSize: 12),
          ),
          TextSpan(
            text: value,
            style: const TextStyle(
              color: Color(0xFF212121),
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

Color _categoryColor(ArrhythmiaWarningCategory category) {
  return switch (category) {
    ArrhythmiaWarningCategory.tachycardia => const Color(0xFFD32F2F),
    ArrhythmiaWarningCategory.bradycardia => const Color(0xFF1565C0),
    ArrhythmiaWarningCategory.arrhythmia => const Color(0xFF6A1B9A),
  };
}

IconData _categoryIcon(ArrhythmiaWarningCategory category) {
  return switch (category) {
    ArrhythmiaWarningCategory.tachycardia => Icons.trending_up,
    ArrhythmiaWarningCategory.bradycardia => Icons.trending_down,
    ArrhythmiaWarningCategory.arrhythmia => Icons.shuffle,
  };
}

/// Tabel format ilmiah: Percobaan ke-, Waktu di Smartwatch/OEM, Waktu
/// Notifikasi UI Muncul, Total Latensi Jeda (∆t dalam detik).
///
/// Hanya menampilkan sampel dari percobaan manual yang terkontrol
/// (tombol "Mulai Percobaan"). Siap langsung disalin ke Word/Docs.

