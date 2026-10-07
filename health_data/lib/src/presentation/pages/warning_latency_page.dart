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

part 'widgets/warning_latency_actions.dart';
part 'widgets/warning_latency_stats.dart';
part 'widgets/warning_latency_table.dart';
part 'widgets/warning_latency_samples.dart';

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
          child: Container(color: const Color(0xFFE0E0E0), height: 1),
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
