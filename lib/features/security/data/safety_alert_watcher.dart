import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/notification_service.dart';
import '../../../core/services/websocket_service.dart';
import '../../authentication/data/auth_providers.dart' show kUseMockData;
import '../../authentication/presentation/auth_controller.dart';
import '../../devices/data/device_providers.dart';
import '../../home/data/home_providers.dart';
import '../../notifications/data/notification_providers.dart';

/// Cảm biến khói / lửa chuyển sang báo động -> thông báo ngay trên thanh thông
/// báo của máy (kênh cảnh báo khẩn) + SnackBar trong app.
///
/// Nghe trực tiếp sự kiện realtime của nhà (`DEVICE_STATE_CHANGED`,
/// `SENSOR_READING_UPDATED`) nên báo ngay khi ESP32 gửi giá trị 1, không phải
/// chờ backend tạo cảnh báo bất thường (cảm biến lửa không có cảnh báo đó).
///
/// Giữ sống toàn app từ `SynaApp`.
final safetyAlertWatcherProvider = Provider<SafetyAlertWatcher?>((ref) {
  if (kUseMockData) return null;
  final userId = ref.watch(
    authControllerProvider.select((state) => state.session?.userId),
  );
  final homeId = ref.watch(currentHomeIdProvider);
  if (userId == null || homeId == null) return null;

  final watcher = SafetyAlertWatcher(
    notifications: ref.watch(notificationServiceProvider),
    messengerKey: ref.watch(scaffoldMessengerKeyProvider),
    deviceInfo: (id) {
      final devices = ref.read(devicesControllerProvider).valueOrNull;
      if (devices == null) return null;
      for (final d in devices) {
        if (d.id == id) {
          return (name: d.name, type: d.rawType ?? '', room: d.subtitle);
        }
      }
      return null;
    },
  );
  final sub = ref
      .watch(webSocketServiceProvider)
      .subscribeJson('/topic/homes/$homeId/events')
      .listen(watcher.onEvent);
  ref.onDispose(sub.cancel);
  return watcher;
});

enum SafetyHazard { smoke, flame }

typedef DeviceInfoLookup =
    ({String name, String type, String? room})? Function(String deviceId);

class SafetyAlertWatcher {
  SafetyAlertWatcher({
    required this.notifications,
    required this.messengerKey,
    required this.deviceInfo,
    this.cooldown = const Duration(minutes: 2),
  });

  final NotificationService notifications;
  final GlobalKey<ScaffoldMessengerState> messengerKey;
  final DeviceInfoLookup deviceInfo;

  /// Không báo lại cùng một cảm biến trong khoảng này (cảm biến số hay nhấp nháy 0/1).
  final Duration cooldown;

  final _alarming = <String, bool>{};
  final _lastNotified = <String, DateTime>{};

  static const _alertWords = {
    '1',
    'TRUE',
    'ON',
    'DETECTED',
    'FIRE',
    'FLAME',
    'SMOKE',
    'GAS',
    'ALARM',
    'ALERT',
    'TRIGGERED',
  };

  /// Khoá trạng thái theo thứ tự ưu tiên (backend gửi kèm nhiều bí danh).
  static const _flagKeys = [
    'flameDetected',
    'smokeDetected',
    'FLAME_SENSOR',
    'SMOKE_SENSOR',
    'flame',
    'fire',
    'smoke',
    'detected',
    'alarm',
    'value',
    'latestValue',
  ];

  void onEvent(Map<String, dynamic> event) {
    final type = event['type']?.toString();
    if (type != 'DEVICE_STATE_CHANGED' && type != 'SENSOR_READING_UPDATED') {
      return;
    }
    final data = event['data'];
    if (data is! Map<String, dynamic>) return;
    final deviceId = (data['deviceId'] ?? data['id'] ?? event['deviceId'])
        ?.toString();
    if (deviceId == null || deviceId.isEmpty) return;

    final info = deviceInfo(deviceId);
    final hazard = hazardOf(
      type: (data['deviceType'] ?? data['type'] ?? info?.type)?.toString(),
      metric: data['metricType']?.toString(),
      name: (data['name'] ?? info?.name)?.toString(),
    );
    if (hazard == null) return;

    final alarm = isAlarm(data);
    if (alarm == null) return;
    final was = _alarming[deviceId];
    _alarming[deviceId] = alarm;
    if (!alarm || was == true) return;

    final now = DateTime.now();
    final last = _lastNotified[deviceId];
    if (last != null && now.difference(last) < cooldown) return;
    _lastNotified[deviceId] = now;

    final name = (data['name'] ?? info?.name)?.toString();
    final room = (data['roomName'] ?? info?.room)?.toString();
    final where = [
      if (name != null && name.isNotEmpty) name,
      if (room != null && room.isNotEmpty) room,
    ].join(' · ');
    final title = hazard == SafetyHazard.flame
        ? '🔥 Cảnh báo lửa!'
        : '💨 Cảnh báo khói!';
    final body = hazard == SafetyHazard.flame
        ? 'Phát hiện lửa${where.isEmpty ? '' : ' tại $where'}. Kiểm tra ngay!'
        : 'Phát hiện khói${where.isEmpty ? '' : ' tại $where'}. Kiểm tra ngay!';

    unawaited(notifications.showLocal(title: title, body: body, urgent: true));
    messengerKey.currentState?.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFFD93A3A),
        duration: const Duration(seconds: 6),
        content: Text('$title\n$body'),
      ),
    );
  }

  /// Loại nguy hiểm suy ra từ loại thiết bị / chỉ số / tên; null = không phải cảm biến khói, lửa.
  static SafetyHazard? hazardOf({String? type, String? metric, String? name}) {
    final code = '${type ?? ''} ${metric ?? ''}'.toUpperCase();
    final label = (name ?? '').toLowerCase();
    if (code.contains('FLAME') ||
        code.contains('FIRE') ||
        label.contains('lửa') ||
        label.contains('flame') ||
        label.contains('fire')) {
      return SafetyHazard.flame;
    }
    if (code.contains('SMOKE') ||
        code.contains('GAS') ||
        label.contains('khói') ||
        label.contains('smoke') ||
        label.contains('gas')) {
      return SafetyHazard.smoke;
    }
    return null;
  }

  /// true = đang báo động, false = bình thường, null = gói tin không có giá trị cảm biến.
  static bool? isAlarm(Map<String, dynamic> data) {
    if (data['safetyTripped'] == true) return true;
    final state = data['currentState'];
    final sources = [if (state is Map<String, dynamic>) state, data];
    for (final source in sources) {
      for (final key in _flagKeys) {
        if (!source.containsKey(key)) continue;
        final v = source[key];
        if (v == null) continue;
        if (v is bool) return v;
        // Cảm biến số (ESP32): 1 = phát hiện, 0 = an toàn.
        if (v is num) return v == 1;
        return _alertWords.contains(v.toString().trim().toUpperCase());
      }
    }
    return null;
  }
}
