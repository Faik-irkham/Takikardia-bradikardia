import 'package:flutter/services.dart';

/// Hasil pemindaian satu perangkat BLE.
class ScanDevice {
  const ScanDevice({
    required this.name,
    required this.address,
    required this.rssi,
  });

  final String name;
  final String address;
  final int rssi;

  String get displayName => name.isEmpty ? '(tanpa nama)' : name;
}

/// Satu pembacaan data kesehatan real-time dari jam.
class HealthReading {
  const HealthReading({
    required this.heartRate,
    required this.oxygen,
    required this.timestamp,
  });

  final int heartRate;
  final int oxygen;
  final DateTime timestamp;

  /// Nilai 0 berarti sensor belum memperoleh pembacaan yang sah.
  bool get isValidHeartRate => heartRate > 0;
}

/// Status sambungan, mengikuti enum ConnectorState di SDK.
enum ConnectorState {
  disconnected,
  preConnecting,
  connecting,
  preConnected,
  connected,
  unknown;

  static ConnectorState parse(String raw) {
    switch (raw) {
      case 'DISCONNECTED':
        return ConnectorState.disconnected;
      case 'PRE_CONNECTING':
        return ConnectorState.preConnecting;
      case 'CONNECTING':
        return ConnectorState.connecting;
      case 'PRE_CONNECTED':
        return ConnectorState.preConnected;
      case 'CONNECTED':
        return ConnectorState.connected;
      default:
        return ConnectorState.unknown;
    }
  }
}

/// Pembungkus Dart untuk SDK FitCloud di sisi Android.
///
/// Perintah dikirim lewat MethodChannel; aliran data diterima lewat tiga
/// EventChannel terpisah agar satu aliran yang gagal tidak menghentikan
/// yang lain.
class FitCloudService {
  static const MethodChannel _method = MethodChannel('fitcloud/method');
  static const EventChannel _scan = EventChannel('fitcloud/scan');
  static const EventChannel _state = EventChannel('fitcloud/state');
  static const EventChannel _heartRate = EventChannel('fitcloud/heart_rate');

  /// Hasil pemindaian. Emisi `null` menandakan pemindaian selesai.
  Stream<ScanDevice?> get scanResults =>
      _scan.receiveBroadcastStream().map((event) {
        final map = Map<String, dynamic>.from(event as Map);
        if (map['done'] == true) return null;
        return ScanDevice(
          name: map['name'] as String? ?? '',
          address: map['address'] as String,
          rssi: map['rssi'] as int? ?? 0,
        );
      });

  Stream<ConnectorState> get connectionState => _state
      .receiveBroadcastStream()
      .map((event) => ConnectorState.parse(event as String));

  Stream<HealthReading> get heartRateStream =>
      _heartRate.receiveBroadcastStream().map((event) {
        final map = Map<String, dynamic>.from(event as Map);
        return HealthReading(
          heartRate: map['heartRate'] as int? ?? 0,
          oxygen: map['oxygen'] as int? ?? 0,
          timestamp: DateTime.fromMillisecondsSinceEpoch(
            map['timestamp'] as int? ?? 0,
          ),
        );
      });

  /// Apakah izin Bluetooth/lokasi yang dibutuhkan sudah diberikan.
  Future<bool> hasPermissions() async =>
      await _method.invokeMethod<bool>('hasPermissions') ?? false;

  /// Memunculkan dialog izin sistem. Hasilnya dicek ulang lewat
  /// [hasPermissions] karena dialog berjalan asinkron di sisi Android.
  Future<void> requestPermissions() =>
      _method.invokeMethod('requestPermissions');

  Future<void> startScan({int seconds = 20}) =>
      _method.invokeMethod('startScan', {'seconds': seconds});

  Future<void> stopScan() => _method.invokeMethod('stopScan');

  /// Menyambung ke jam.
  ///
  /// [bind] `false` adalah mode login — aman, tidak mengubah apa pun di jam.
  /// [bind] `true` adalah pendaftaran pertama kali dan **menghapus data
  /// yang tersimpan di jam**. Selalu coba mode login lebih dulu.
  Future<void> connect({
    required String address,
    required String userId,
    required bool bind,
  }) =>
      _method.invokeMethod('connect', {
        'address': address,
        'userId': userId,
        'bind': bind,
      });

  Future<void> disconnect() => _method.invokeMethod('disconnect');

  Future<void> startHeartRate() => _method.invokeMethod('startHeartRate');

  Future<void> stopHeartRate() => _method.invokeMethod('stopHeartRate');
}
