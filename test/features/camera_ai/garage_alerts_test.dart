import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syna/core/services/notification_service.dart';
import 'package:syna/core/services/notification_throttle.dart';
import 'package:syna/features/camera_ai/data/garage_alert_settings.dart';
import 'package:syna/features/camera_ai/data/perception_alerts.dart';
import 'package:syna/features/camera_ai/data/perception_client.dart';
import 'package:syna/features/camera_ai/domain/perception_models.dart';

class _FakeClient implements PerceptionClient {
  List<PlateEvent> events = [];

  @override
  Future<PerceptionNotifications> notifications({double? since}) async =>
      const PerceptionNotifications(now: 1, items: []);

  @override
  Future<List<PlateEvent>> garageEvents({int limit = 10}) async => events;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNotifications implements NotificationService {
  final titles = <String>[];

  @override
  Future<void> showLocal({
    required String title,
    required String body,
    bool urgent = false,
  }) async => titles.add(title);

  @override
  dynamic noSuchMethod(Invocation invocation) async {}
}

PlateEvent _event(
  int second,
  PlateVerdict verdict, [
  String plate = '30A12345',
]) => PlateEvent(
  display: plate,
  owner: '',
  verdict: verdict,
  message: '',
  time: DateTime(2026, 12, 1, 8, 0, second),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeClient client;
  late _FakeNotifications shown;
  late DateTime now;
  var settings = const GarageAlertSettings();
  late PerceptionAlertWatcher watcher;

  setUp(() async {
    client = _FakeClient();
    shown = _FakeNotifications();
    now = DateTime(2026, 12, 1, 8);
    settings = const GarageAlertSettings(repeatMinutes: 5);
    watcher = PerceptionAlertWatcher(
      client: client,
      notifications: shown,
      messengerKey: GlobalKey<ScaffoldMessengerState>(),
      throttle: NotificationThrottle(clock: () => now),
      garageSettings: () => settings,
    );
    await watcher.poll(); // lần đầu: chỉ ghi nhớ, không báo xe cũ
  });

  Future<void> add(PlateEvent e) async {
    client.events = [e, ...client.events];
    await watcher.poll();
  }

  test('spoof of the same plate: once, again only after the window', () async {
    await add(_event(1, PlateVerdict.spoof));
    await add(_event(2, PlateVerdict.spoof));
    now = now.add(const Duration(minutes: 4));
    await add(_event(3, PlateVerdict.spoof));
    expect(shown.titles, hasLength(1));

    now = now.add(const Duration(minutes: 2)); // > 5 phút từ lần báo đầu
    await add(_event(4, PlateVerdict.spoof));
    expect(shown.titles, hasLength(2));
    expect(shown.titles.last, contains('giả mạo'));
  });

  test('unknown plates notify only when the switch is on', () async {
    await add(_event(1, PlateVerdict.unknown, '29B99999'));
    expect(shown.titles, isEmpty);

    settings = const GarageAlertSettings(unknownPlateAlerts: true);
    await add(_event(2, PlateVerdict.unknown, '29B99999'));
    expect(shown.titles.single, contains('xe lạ'));
  });
}
