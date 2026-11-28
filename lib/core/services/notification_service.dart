import 'dart:io';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final notificationServiceProvider = Provider<NotificationService>((ref) {
  // flutter_local_notifications chỉ hỗ trợ mobile/desktop Apple/Linux;
  // các nền tảng khác (web, Windows dev) dùng bản no-op.
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS)) {
    return LocalNotificationService();
  }
  return DeferredNotificationService();
});

abstract interface class NotificationService {
  Future<void> initialize();

  Future<void> requestPermissionWithContext();

  Future<void> registerDeviceToken(String token);

  Future<void> handleNotificationTap(Uri deepLink);

  /// Hiện notification trên thanh trạng thái hệ thống (app đang foreground).
  Future<void> showLocal({required String title, required String body});
}

class DeferredNotificationService implements NotificationService {
  @override
  Future<void> initialize() async {}

  @override
  Future<void> requestPermissionWithContext() async {}

  @override
  Future<void> registerDeviceToken(String token) async {}

  @override
  Future<void> handleNotificationTap(Uri deepLink) async {}

  @override
  Future<void> showLocal({required String title, required String body}) async {}
}

/// Local notification qua flutter_local_notifications — dùng cho thông báo
/// automation khi app đang chạy (chưa có FCM/phần cứng).
class LocalNotificationService implements NotificationService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  int _notificationId = 0;

  /// Logo Hesta (chữ H) trên thanh trạng thái: Android chỉ dùng kênh alpha của
  /// icon nhỏ (vẽ màu trắng), nên cần bản trắng trên nền trong suốt
  /// (`res/drawable-*/ic_stat_hesta.png`); logo màu đầy đủ hiện ở ảnh lớn.
  static const _statusIcon = 'ic_stat_hesta';
  static const _brandColor = Color(0xFF141414);

  static const AndroidNotificationDetails _androidDetails =
      AndroidNotificationDetails(
        'automation',
        'Automation',
        channelDescription: 'Thông báo khi automation/hẹn giờ được thực thi',
        importance: Importance.high,
        priority: Priority.high,
        icon: _statusIcon,
        largeIcon: DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
        color: _brandColor,
      );

  @override
  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    const settings = InitializationSettings(
      android: AndroidInitializationSettings(_statusIcon),
      iOS: DarwinInitializationSettings(),
      macOS: DarwinInitializationSettings(),
    );
    await _plugin.initialize(settings);
    _initialized = true;
  }

  @override
  Future<void> requestPermissionWithContext() async {
    await initialize();
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()
        ?.requestPermissions(alert: true, badge: true, sound: true);
  }

  @override
  Future<void> registerDeviceToken(String token) async {
    // FCM chưa dùng — sẽ nối khi có phần cứng/push từ server.
  }

  @override
  Future<void> handleNotificationTap(Uri deepLink) async {}

  @override
  Future<void> showLocal({required String title, required String body}) async {
    await initialize();
    await _plugin.show(
      _notificationId++,
      title,
      body,
      const NotificationDetails(
        android: _androidDetails,
        iOS: DarwinNotificationDetails(),
        macOS: DarwinNotificationDetails(),
      ),
    );
  }
}
