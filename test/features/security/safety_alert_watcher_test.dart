import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syna/core/services/notification_service.dart';
import 'package:syna/features/security/data/safety_alert_watcher.dart';

class _FakeNotifications implements NotificationService {
  final shown = <({String title, String body, bool urgent})>[];

  @override
  Future<void> showLocal({
    required String title,
    required String body,
    bool urgent = false,
  }) async => shown.add((title: title, body: body, urgent: urgent));

  @override
  Future<void> initialize() async {}

  @override
  Future<void> requestPermissionWithContext() async {}

  @override
  Future<void> registerDeviceToken(String token) async {}

  @override
  Future<void> handleNotificationTap(Uri deepLink) async {}
}

Map<String, dynamic> _state(String id, String type, Object value) => {
  'type': 'DEVICE_STATE_CHANGED',
  'data': {
    'id': id,
    'name': type == 'FLAME_SENSOR' ? 'Cảm biến lửa' : 'Cảm biến khói',
    'deviceType': type,
    'currentState': {type: value},
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('flame / smoke rising edge -> one urgent notification', () {
    final fake = _FakeNotifications();
    final watcher = SafetyAlertWatcher(
      notifications: fake,
      messengerKey: GlobalKey<ScaffoldMessengerState>(),
      deviceInfo: (_) => null,
    );

    watcher.onEvent(_state('f1', 'FLAME_SENSOR', 0));
    expect(fake.shown, isEmpty);
    watcher.onEvent(_state('f1', 'FLAME_SENSOR', 1));
    watcher.onEvent(
      _state('f1', 'FLAME_SENSOR', 1),
    ); // vẫn đang cháy: không báo lại
    expect(fake.shown, hasLength(1));
    expect(fake.shown.single.urgent, isTrue);
    expect(fake.shown.single.title, contains('lửa'));

    watcher.onEvent({
      'type': 'SENSOR_READING_UPDATED',
      'data': {'deviceId': 's1', 'metricType': 'SMOKE_SENSOR', 'value': 1},
    });
    expect(fake.shown, hasLength(2));
    expect(fake.shown.last.title, contains('khói'));
  });

  test('ignores non-safety devices and analog gas ppm', () {
    expect(
      SafetyAlertWatcher.hazardOf(type: 'LIGHT', metric: null, name: 'Đèn'),
      isNull,
    );
    expect(SafetyAlertWatcher.isAlarm({'gas': 350}), isNot(isTrue));
    expect(SafetyAlertWatcher.isAlarm({'smoke': 350}), isFalse);
    expect(SafetyAlertWatcher.isAlarm({'safetyTripped': true}), isTrue);
    expect(SafetyAlertWatcher.isAlarm({'name': 'x'}), isNull);
  });
}
