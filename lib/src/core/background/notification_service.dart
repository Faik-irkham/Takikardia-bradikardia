import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../domain/entities/arrhythmia_warning_entity.dart';

/// Layanan notifikasi lokal.
///
/// Digunakan untuk menampilkan peringatan kesehatan saat aplikasi berada di
/// latar belakang atau tertutup. Notifikasi muncul di pusat notifikasi
/// perangkat sehingga pengguna tetap menerima alert tanpa membuka aplikasi.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  static const String _warningChannelId = 'health_warning_channel';
  static const String _warningChannelName = 'Peringatan Kesehatan';
  static const String _warningChannelDescription =
      'Peringatan dini takikardia, bradikardia, dan aritmia dari data '
      'Health Connect.';

  static const int _warningNotificationId = 1001;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: iosInit,
    );

    await _plugin.initialize(settings: initSettings);

    // Buat channel Android secara eksplisit (diperlukan API 26+).
    final androidImpl = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidImpl != null) {
      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          _warningChannelId,
          _warningChannelName,
          description: _warningChannelDescription,
          importance: Importance.high,
          playSound: true,
        ),
      );

      // Minta izin notifikasi (Android 13+).
      await androidImpl.requestNotificationsPermission();
    }

    _initialized = true;
    debugPrint('[NotificationService] Initialized');
  }

  /// Tampilkan notifikasi peringatan jika warning aktif.
  Future<void> showWarningNotification(ArrhythmiaWarningEntity warning) async {
    if (!_initialized) {
      await initialize();
    }
    if (!warning.hasAlert) return;

    final categoryLabelText = warning.categories.isEmpty
        ? 'Peringatan dini'
        : warning.categorySummary;

    final body = warning.reasons.isEmpty
        ? warning.message
        : warning.reasons.take(2).join(' · ');

    final androidDetails = AndroidNotificationDetails(
      _warningChannelId,
      _warningChannelName,
      channelDescription: _warningChannelDescription,
      importance: Importance.high,
      priority: _priorityFor(warning.level),
      category: AndroidNotificationCategory.reminder,
      styleInformation: BigTextStyleInformation(body),
      ticker: categoryLabelText,
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _plugin.show(
      id: _warningNotificationId,
      title: '$categoryLabelText · ${warning.title}',
      body: body,
      notificationDetails: details,
    );

    debugPrint(
      '[NotificationService] Warning notif ditampilkan: ${warning.title}',
    );
  }

  Priority _priorityFor(ArrhythmiaWarningLevel level) {
    return switch (level) {
      ArrhythmiaWarningLevel.critical => Priority.max,
      ArrhythmiaWarningLevel.high => Priority.high,
      ArrhythmiaWarningLevel.elevated => Priority.defaultPriority,
      ArrhythmiaWarningLevel.low => Priority.low,
      ArrhythmiaWarningLevel.none => Priority.min,
    };
  }

  Future<void> cancelAll() => _plugin.cancelAll();
}
