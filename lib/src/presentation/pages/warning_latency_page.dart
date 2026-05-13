import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../data/services/warning_latency_tracker.dart';
import '../../domain/entities/arrhythmia_warning_entity.dart';
import '../../domain/entities/health_metric_entity.dart';
import '../../domain/entities/warning_latency_sample_entity.dart';
import '../bloc/health_sync_bloc.dart';

/// Halaman Pengujian Latensi Peringatan.
///
/// Menampilkan waktu dari data di Health Connect (hasil sinkronisasi OEM)
/// sampai peringatan muncul di aplikasi.
class WarningLatencyPage extends StatelessWidget {
  const WarningLatencyPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tracker = context.read<HealthSyncBloc>().warningLatencyTracker;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF212121),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Latensi Peringatan',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            color: const Color(0xFFE0E0E0),
            height: 1,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Bantuan',
            icon: const Icon(Icons.help_outline),
            onPressed: () => _showHelp(context),
          ),
        ],
      ),
      body: StreamBuilder<WarningLatencySampleEntity>(
        stream: tracker.sampleStream,
        builder: (context, _) {
          return _LatencyBody(tracker: tracker);
        },
      ),
    );
  }

  void _showHelp(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tentang Pengujian Ini'),
        content: const SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pengujian mengukur tiga komponen waktu:',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              SizedBox(height: 8),
              _HelpItem(
                title: 'OEM → Health Connect',
                description:
                    'Selisih antara timestamp data di Health Connect dengan '
                    'waktu aplikasi menerima data. Mencerminkan delay '
                    'sinkronisasi dari wearable/aplikasi OEM plus interval '
                    'polling aplikasi.',
              ),
              _HelpItem(
                title: 'Health Connect → Aplikasi',
                description:
                    'Waktu pemrosesan internal: dari data diterima sampai '
                    'warning tampil di layar.',
              ),
              _HelpItem(
                title: 'End-to-End',
                description:
                    'Total dari timestamp sensor di Health Connect sampai '
                    'peringatan muncul di layar aplikasi.',
              ),
              SizedBox(height: 12),
              Text(
                'Sampel baru dicatat hanya ketika level peringatan berubah '
                'atau data pemicu lebih baru dari sampel sebelumnya. Dengan '
                'begitu satu peringatan tidak dihitung berulang.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }
}

class _HelpItem extends StatelessWidget {
  const _HelpItem({required this.title, required this.description});

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '• $title',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 2),
            child: Text(description),
          ),
        ],
      ),
    );
  }
}

/// Card untuk menjalankan percobaan manual terkontrol.
///
/// Flow pengujian:
///   1. User tekan "Mulai Percobaan".
///   2. User lakukan aktivitas kecil (jalan 20–30 detik, bangun dari duduk,
///      atau naik tangga) agar smartwatch mencatat heart rate/step baru.
///   3. Aplikasi menunggu data baru dari Health Connect.
///   4. Sampel otomatis masuk ke Tabel 2 ilmiah.
class _ManualTrialCard extends StatefulWidget {
  const _ManualTrialCard({required this.tracker, required this.onChanged});

  final WarningLatencyTracker tracker;
  final VoidCallback onChanged;

  @override
  State<_ManualTrialCard> createState() => _ManualTrialCardState();
}

class _ManualTrialCardState extends State<_ManualTrialCard> {
  StreamSubscription<WarningLatencySampleEntity>? _sub;
  Timer? _tickTimer;
  DateTime? _armedAt;

  @override
  void initState() {
    super.initState();
    _sub = widget.tracker.sampleStream.listen(_onNewSample);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _tickTimer?.cancel();
    super.dispose();
  }

  void _onNewSample(WarningLatencySampleEntity sample) {
    if (sample.triggerMode == SampleTriggerMode.manualTrial) {
      _tickTimer?.cancel();
      _armedAt = null;
      if (mounted) {
        setState(() {});
        widget.onChanged();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.green.shade700,
            content: Text(
              'Percobaan tercatat · ∆t = ${sample.endToEndLatency.inSeconds} detik',
            ),
          ),
        );
      }
    } else if (mounted) {
      // Sampel otomatis lain (data baru / warning change) — refresh UI saja.
      widget.onChanged();
    }
  }

  void _startTrial() {
    widget.tracker.armManualTrial();
    _armedAt = DateTime.now();
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    setState(() {});
  }

  void _cancelTrial() {
    widget.tracker.cancelManualTrial();
    _tickTimer?.cancel();
    _armedAt = null;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final armed = widget.tracker.isManualTrialArmed;
    final waitedSeconds = _armedAt == null
        ? 0
        : DateTime.now().difference(_armedAt!).inSeconds;

    return Card(
      elevation: 2,
      color: armed ? const Color(0xFFFFF3E0) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: armed ? const Color(0xFFE65100) : const Color(0xFF1565C0),
          width: 1.5,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  armed ? Icons.hourglass_top : Icons.science_outlined,
                  color: armed ? const Color(0xFFE65100) : const Color(0xFF1565C0),
                ),
                const SizedBox(width: 8),
                Text(
                  armed
                      ? 'Menunggu Data Baru…'
                      : 'Percobaan Terkontrol',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: armed ? const Color(0xFFE65100) : const Color(0xFF1565C0),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (armed) ...[
              const Text(
                'Lakukan aktivitas kecil sekarang agar smartwatch mencatat '
                'data baru: jalan 20–30 detik, bangun dari duduk, atau naik '
                'tangga singkat. Sampel akan masuk otomatis.',
                style: TextStyle(color: Color(0xFF212121)),
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                backgroundColor: Colors.orange.shade100,
                color: const Color(0xFFE65100),
                minHeight: 6,
              ),
              const SizedBox(height: 6),
              Text(
                'Sudah menunggu ${waitedSeconds}s',
                style: const TextStyle(color: Color(0xFF424242), fontSize: 12),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _cancelTrial,
                icon: const Icon(Icons.close),
                label: const Text('Batalkan'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFE65100),
                  side: const BorderSide(color: Color(0xFFE65100)),
                ),
              ),
            ] else ...[
              const Text(
                'Karena Anda dalam kondisi normal, pengujian tidak menunggu '
                'warning. Tekan tombol di bawah, lakukan aktivitas kecil, '
                'lalu sistem mencatat selisih waktu data smartwatch → UI '
                'aplikasi.',
                style: TextStyle(color: Color(0xFF212121)),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1565C0),
                ),
                onPressed: _startTrial,
                icon: const Icon(Icons.play_arrow),
                label: const Text('Mulai Percobaan'),
              ),
              const SizedBox(height: 6),
              Text(
                'Total percobaan tercatat: '
                '${widget.tracker.manualTrialSamples.length}',
                style: const TextStyle(color: Color(0xFF424242), fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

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

class _IntroCard extends StatelessWidget {
  const _IntroCard({required this.hasData});

  final bool hasData;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      color: const Color(0xFFE8EAF6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFF3949AB), width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.timer_outlined, color: Color(0xFF1A237E)),
                SizedBox(width: 8),
                Text(
                  'Latensi Peringatan',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1A237E),
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Mengukur waktu dari data tercatat di smartwatch/OEM (hadir '
              'di Health Connect) sampai aplikasi menampilkannya di UI. '
              'Tetap bekerja walau tidak ada peringatan aktif — sampel '
              'tercatat setiap kali ada data baru.',
              style: TextStyle(color: Color(0xFF212121)),
            ),
            if (!hasData) ...[
              const SizedBox(height: 12),
              const Text(
                'Belum ada sampel. Tekan "Mulai Percobaan" atau tunggu '
                'sinkronisasi berikutnya dari smartwatch.',
                style: TextStyle(
                  fontStyle: FontStyle.italic,
                  color: Color(0xFF424242),
                ),
              ),
            ],
          ],
        ),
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
class _ScientificTableCard extends StatelessWidget {
  const _ScientificTableCard({required this.samples});

  final List<WarningLatencySampleEntity> samples;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFF388E3C), width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Tabel 2. Sampel Pengujian Latensi Sinkronisasi',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Color(0xFF1B5E20),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Salin tabel (TSV)',
                  icon: const Icon(Icons.copy, size: 20, color: Color(0xFF388E3C)),
                  onPressed:
                      samples.isEmpty ? null : () => _copyTsv(context),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Hanya mencantumkan percobaan terkontrol. Format siap disalin '
              'ke Word / Google Docs. ∆t = selisih antara waktu notifikasi '
              'UI muncul dengan waktu data di smartwatch/OEM.',
              style: TextStyle(color: Color(0xFF424242), fontSize: 12),
            ),
            const SizedBox(height: 12),
            if (samples.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Belum ada percobaan. Gunakan tombol "Mulai Percobaan" di '
                  'atas untuk menambah baris.',
                  style: TextStyle(
                    color: Color(0xFF616161),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columnSpacing: 18,
                  headingRowHeight: 40,
                  dataRowMinHeight: 36,
                  dataRowMaxHeight: 42,
                  headingRowColor: WidgetStateProperty.all(
                    const Color(0xFFE8F5E9),
                  ),
                  headingTextStyle: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1B5E20),
                  ),
                  columns: const [
                    DataColumn(label: Text('Percobaan Ke-')),
                    DataColumn(label: Text('Waktu di Smartwatch/OEM')),
                    DataColumn(label: Text('Waktu Notifikasi UI Muncul')),
                    DataColumn(
                      label: Text('Total Latensi Jeda (∆t)'),
                      numeric: true,
                    ),
                  ],
                  rows: [
                    for (var i = 0; i < samples.length; i++)
                      _buildRow(i + 1, samples[i]),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  DataRow _buildRow(int trial, WarningLatencySampleEntity s) {
    final oem = _oemFormat.format(s.triggerMetricTimestamp);
    final ui = _uiFormat.format(s.warningDisplayedAt);
    final deltaSeconds = s.endToEndLatency.inMilliseconds / 1000.0;
    return DataRow(
      cells: [
        DataCell(Text('$trial')),
        DataCell(Text(oem)),
        DataCell(Text(ui)),
        DataCell(Text('${deltaSeconds.toStringAsFixed(0)} detik')),
      ],
    );
  }

  Future<void> _copyTsv(BuildContext context) async {
    final buffer = StringBuffer()
      ..writeln(
        'Percobaan Ke-\tWaktu di Smartwatch/OEM\t'
        'Waktu Notifikasi UI Muncul\tTotal Latensi Jeda (∆t)',
      );
    for (var i = 0; i < samples.length; i++) {
      final s = samples[i];
      final delta = s.endToEndLatency.inMilliseconds / 1000.0;
      buffer.writeln(
        '${i + 1}\t'
        '${_oemFormat.format(s.triggerMetricTimestamp)}\t'
        '${_uiFormat.format(s.warningDisplayedAt)}\t'
        '${delta.toStringAsFixed(0)} detik',
      );
    }
    await Clipboard.setData(ClipboardData(text: buffer.toString()));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Tabel disalin. Tempel ke Word/Docs lalu Insert Table.'),
      ),
    );
  }

  // Format waktu sesuai contoh: smartwatch HH:mm:ss, UI HH:mm.
  static final DateFormat _oemFormat = DateFormat('HH:mm:ss');
  static final DateFormat _uiFormat = DateFormat('HH:mm');
}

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

class _ActionsRow extends StatelessWidget {
  const _ActionsRow({required this.tracker});

  final WarningLatencyTracker tracker;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: tracker.samples.isEmpty
                ? null
                : () => _copyCsv(context),
            icon: const Icon(Icons.copy_all),
            label: const Text('Salin CSV'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: tracker.samples.isEmpty
                ? null
                : () => _confirmClear(context),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Hapus Riwayat'),
          ),
        ),
      ],
    );
  }

  Future<void> _copyCsv(BuildContext context) async {
    final csv = tracker.exportCsv();
    await Clipboard.setData(ClipboardData(text: csv));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('CSV latensi disalin ke clipboard')),
    );
  }

  void _confirmClear(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Riwayat?'),
        content: const Text('Semua sampel latensi akan dihapus.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton.tonal(
            onPressed: () {
              tracker.clear();
              Navigator.pop(ctx);
              // Trigger rebuild via setState on parent by tapping scaffold?
              // Stream won't fire on clear, so force via Navigator pop.
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Riwayat dihapus')),
                );
              }
            },
            child: const Text('Hapus'),
          ),
        ],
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
