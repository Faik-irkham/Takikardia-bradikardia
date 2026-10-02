import 'dart:async';

import 'package:flutter/material.dart';

import 'fitcloud_service.dart';

/// Halaman uji kelayakan SDK FitCloud.
///
/// Satu pertanyaan yang ingin dijawab: bisakah aplikasi pihak ketiga
/// menyambung ke Aolon Cross dan membaca detak jantung tanpa melalui
/// aplikasi FitCloud Pro maupun Google Health Connect?
class SpikePage extends StatefulWidget {
  const SpikePage({super.key, required this.service});

  final FitCloudService service;

  @override
  State<SpikePage> createState() => _SpikePageState();
}

class _SpikePageState extends State<SpikePage> {
  /// userId bebas ditentukan aplikasi, tapi harus konsisten — jam menolak
  /// login dengan userId yang berbeda dari saat bind.
  static const _userId = 'uad-spike-01';

  final List<String> _log = [];
  final List<ScanDevice> _devices = [];
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  ScanDevice? _selected;
  ConnectorState _state = ConnectorState.disconnected;
  int? _lastHeartRate;
  bool _measuring = false;

  @override
  void initState() {
    super.initState();

    _subscriptions.add(widget.service.connectionState.listen((state) {
      setState(() => _state = state);
      _write('Status: ${state.name}');
      if (state == ConnectorState.connected) {
        _write('TERSAMBUNG — lanjut ke langkah 5.');
      }
    }, onError: (Object e) => _write('Aliran status error: $e')));

    _subscriptions.add(widget.service.scanResults.listen((device) {
      if (device == null) {
        _write('Pemindaian selesai. ${_devices.length} perangkat.');
        return;
      }
      if (_devices.any((d) => d.address == device.address)) return;
      setState(() => _devices.add(device));
      _write('Ditemukan: ${device.displayName}  ${device.address}  '
          'rssi=${device.rssi}');
    }, onError: (Object e) => _write('Pemindaian error: $e')));

    _subscriptions.add(widget.service.heartRateStream.listen((reading) {
      if (reading.isValidHeartRate) {
        setState(() => _lastHeartRate = reading.heartRate);
        _write('HR = ${reading.heartRate} bpm'
            '${reading.oxygen > 0 ? '   SpO2 = ${reading.oxygen}%' : ''}');
      } else {
        _write('HR belum valid (0) — pastikan jam menempel di pergelangan');
      }
    }, onError: (Object e) => _write('Pengukuran error: $e')));

    _write('Siap. Mulai dari langkah 1.');
  }

  @override
  void dispose() {
    for (final s in _subscriptions) {
      s.cancel();
    }
    super.dispose();
  }

  void _write(String message) {
    final now = TimeOfDay.now();
    final stamp = '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}';
    setState(() => _log.insert(0, '[$stamp] $message'));
  }

  // ─── Langkah 1: izin ──────────────────────────────────────────────────

  Future<void> _requestPermissions() async {
    if (await widget.service.hasPermissions()) {
      _write('Izin sudah diberikan.');
      return;
    }

    await widget.service.requestPermissions();

    // Dialog izin berjalan asinkron di sisi Android, jadi hasilnya dicek
    // ulang setelah pengguna sempat menjawab.
    await Future<void>.delayed(const Duration(seconds: 2));
    final granted = await widget.service.hasPermissions();
    _write(granted
        ? 'Izin diberikan.'
        : 'Izin belum lengkap — tekan lagi setelah menjawab dialog.');
  }

  // ─── Langkah 2: pindai ────────────────────────────────────────────────

  Future<void> _scan() async {
    setState(() {
      _devices.clear();
      _selected = null;
    });
    _write('Memindai 20 detik...');
    await widget.service.startScan();
  }

  // ─── Langkah 3 & 4: sambung ───────────────────────────────────────────

  Future<void> _connectLogin() async {
    final device = _selected;
    if (device == null) {
      _write('Pilih perangkat dari daftar hasil pindai dulu.');
      return;
    }
    _write('Menyambung (mode LOGIN) ke ${device.address} ...');
    await widget.service.connect(
      address: device.address,
      userId: _userId,
      bind: false,
    );
  }

  Future<void> _connectBind() async {
    final device = _selected;
    if (device == null) {
      _write('Pilih perangkat dari daftar hasil pindai dulu.');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('BIND menghapus data jam'),
        content: const Text(
          'Bind akan MENGHAPUS data pada jam (langkah, tidur, detak jantung) '
          'dan kemungkinan besar melepas ikatan dengan FitCloud Pro.\n\n'
          'Akibatnya jalur Health Connect yang sekarang berjalan bisa ikut '
          'terputus, dan perlu dipasangkan ulang lewat FitCloud Pro.\n\n'
          'Pastikan data yang masih dibutuhkan sudah tersalin. Lanjutkan?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ya, bind'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    _write('Menyambung (mode BIND) ke ${device.address} ...');
    await widget.service.connect(
      address: device.address,
      userId: _userId,
      bind: true,
    );
  }

  // ─── Langkah 5: detak jantung ─────────────────────────────────────────

  Future<void> _toggleMeasurement() async {
    if (_measuring) {
      await widget.service.stopHeartRate();
      setState(() => _measuring = false);
      _write('Pengukuran dihentikan.');
      return;
    }

    if (_state != ConnectorState.connected) {
      _write('Belum tersambung (status: ${_state.name}).');
      return;
    }

    await widget.service.startHeartRate();
    setState(() => _measuring = true);
    _write('Pengukuran detak jantung dimulai.');
  }

  // ─── UI ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final connected = _state == ConnectorState.connected;

    return Scaffold(
      appBar: AppBar(
        title: const Text('FitCloud SDK — Uji Kelayakan'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(28),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.only(left: 16, bottom: 8),
            child: Text(
              'Status: ${_state.name}'
              '${_lastHeartRate != null ? '   •   HR terakhir: $_lastHeartRate bpm' : ''}',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton.tonal(
                  onPressed: _requestPermissions,
                  child: const Text('1. Izin'),
                ),
                FilledButton.tonal(
                  onPressed: _scan,
                  child: const Text('2. Pindai'),
                ),
                FilledButton.tonal(
                  onPressed: _connectLogin,
                  child: const Text('3. Sambung (LOGIN)'),
                ),
                FilledButton.tonal(
                  onPressed: _connectBind,
                  style: FilledButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  child: const Text('4. BIND (hapus data)'),
                ),
                FilledButton(
                  onPressed: _toggleMeasurement,
                  child: Text(_measuring ? '5. Stop HR' : '5. Baca HR'),
                ),
                if (connected)
                  TextButton(
                    onPressed: () async {
                      await widget.service.disconnect();
                      setState(() => _measuring = false);
                    },
                    child: const Text('Putuskan'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (_devices.isNotEmpty) ...[
              const Text('Hasil pindai (ketuk untuk memilih):'),
              SizedBox(
                height: 110,
                child: ListView.builder(
                  itemCount: _devices.length,
                  itemBuilder: (context, i) {
                    final d = _devices[i];
                    return ListTile(
                      dense: true,
                      selected: _selected?.address == d.address,
                      title: Text(d.displayName),
                      subtitle: Text('${d.address}   rssi ${d.rssi}'),
                      onTap: () {
                        setState(() => _selected = d);
                        _write('Dipilih: ${d.displayName} (${d.address})');
                      },
                    );
                  },
                ),
              ),
              const Divider(),
            ],
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ListView.builder(
                  reverse: false,
                  itemCount: _log.length,
                  itemBuilder: (context, i) => Text(
                    _log[i],
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
