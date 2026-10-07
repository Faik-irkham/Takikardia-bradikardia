part of '../warning_latency_page.dart';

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

