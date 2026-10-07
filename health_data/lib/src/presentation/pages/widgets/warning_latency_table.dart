part of '../warning_latency_page.dart';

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

