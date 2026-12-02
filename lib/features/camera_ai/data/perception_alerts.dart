import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/notification_service.dart';
import '../../../core/services/notification_throttle.dart';
import '../../notifications/data/notification_providers.dart';
import '../domain/perception_models.dart';
import 'garage_alert_settings.dart';
import 'perception_client.dart';

/// Hỏi perception service vài giây / lần và hiện thông báo mới lên thanh thông
/// báo của tablet (+ SnackBar trong app):
/// - Camera giám sát: con xem TV / chơi máy tính quá số phút cho phép.
/// - Camera cửa chính: phát hiện người lạ (khi bật nút "Thông báo người lạ").
/// - Camera có chống giả mạo (cửa chính, phòng con): phát hiện khuôn mặt giả mạo.
/// - Camera Garage: nghi giả mạo biển số (+ xe lạ khi bật "Thông báo xe lạ"); xe được phép / đã mở
///   cửa chỉ hiện SnackBar trong app, không lên thanh thông báo.
///
/// Giữ sống toàn app từ `SynaApp` (giống `notificationsControllerProvider`).
final perceptionAlertWatcherProvider = Provider<PerceptionAlertWatcher>((ref) {
  final watcher = PerceptionAlertWatcher(
    client: ref.watch(perceptionClientProvider),
    notifications: ref.watch(notificationServiceProvider),
    messengerKey: ref.watch(scaffoldMessengerKeyProvider),
    throttle: ref.watch(notificationThrottleProvider),
    // Đọc lúc dùng (không watch) để đổi cài đặt không tạo lại watcher.
    garageSettings: () => ref.read(garageAlertSettingsProvider),
  )..start();
  ref.onDispose(watcher.dispose);
  return watcher;
});

class PerceptionAlertWatcher {
  PerceptionAlertWatcher({
    required this.client,
    required this.notifications,
    required this.messengerKey,
    required this.throttle,
    required this.garageSettings,
    this.interval = const Duration(seconds: 5),
  });

  final NotificationThrottle throttle;
  final GarageAlertSettings Function() garageSettings;

  /// Thông báo camera AI khác (người lạ trước cửa, quá giờ TV...): cùng loại + cùng nội dung
  /// chỉ báo 1 lần trong khoảng này.
  static const otherRepeatWindow = Duration(minutes: 2);

  final PerceptionClient client;
  final NotificationService notifications;
  final GlobalKey<ScaffoldMessengerState> messengerKey;
  final Duration interval;

  /// Lùi mốc thời gian một chút mỗi lần hỏi để không lỡ thông báo vừa ghi
  /// đúng lúc hỏi; trùng lặp được lọc theo id.
  static const _overlapSeconds = 5.0;

  Timer? _timer;
  bool _polling = false;
  bool _permissionAsked = false;
  double? _since;
  final _shown = <String>{};

  /// Lượt xe garage đã thấy; null = chưa hỏi lần nào (lần đầu chỉ ghi nhớ,
  /// không báo lại xe cũ khi mở app).
  Set<String>? _garageSeen;

  void start() {
    _timer ??= Timer.periodic(interval, (_) => unawaited(poll()));
    unawaited(poll());
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }

  static String _garageKey(PlateEvent e) =>
      '${e.time?.millisecondsSinceEpoch ?? 0}|${e.display}|${e.verdict.name}';

  Future<void> _pollGarage() async {
    final List<PlateEvent> events;
    try {
      events = await client.garageEvents(limit: 10);
    } on PerceptionException {
      return; // máy chủ chưa có garage: bỏ qua
    }
    final seen = _garageSeen;
    if (seen == null) {
      _garageSeen = {for (final e in events) _garageKey(e)};
      return;
    }
    final settings = garageSettings();
    // Cũ trước, mới sau để thông báo đúng thứ tự.
    for (final e in events.reversed) {
      if (!seen.add(_garageKey(e))) continue;
      // Xe lạ: chỉ báo khi người dùng bật "Thông báo xe lạ".
      if (e.verdict == PlateVerdict.unknown && !settings.unknownPlateAlerts) {
        continue;
      }
      // Chống spam: cùng biển số + cùng kết quả (vd. nghi giả mạo) chỉ báo 1 lần
      // trong N phút; xe đứng trước camera bị nhận diện lại liên tục cũng chỉ 1 thông báo.
      final plateKey = e.display.replaceAll(RegExp(r'[^0-9A-Za-z]'), '');
      if (!throttle.allow(
        'garage:${e.verdict.name}:$plateKey',
        settings.repeatWindow,
      )) {
        continue;
      }
      final plate = e.display.isEmpty ? 'không rõ biển' : e.display;
      final title = switch (e.verdict) {
        PlateVerdict.opened => 'Garage: xe $plate vào — đã mở cửa',
        PlateVerdict.allowed => 'Garage: xe $plate được phép',
        PlateVerdict.spoof => 'Garage: nghi giả mạo biển số $plate',
        PlateVerdict.unknown => 'Garage: xe lạ $plate',
      };
      final body = [
        if (e.owner.isNotEmpty) 'Chủ xe: ${e.owner}',
        if (e.message.isNotEmpty) e.message,
      ].join(' · ');
      // Xe được phép / đã mở cửa: chỉ báo nhẹ trong app, không lên thanh thông báo.
      // Thanh thông báo chỉ dành cho nghi giả mạo (và xe lạ khi bật "Thông báo xe lạ").
      final allowedCar =
          e.verdict == PlateVerdict.allowed || e.verdict == PlateVerdict.opened;
      if (!allowedCar) {
        await notifications.showLocal(
          title: title,
          body: body.isEmpty ? 'Camera Garage vừa ghi nhận một lượt xe' : body,
          urgent: true,
        );
      }
      messengerKey.currentState?.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 5),
          content: Text(title),
        ),
      );
    }
    while (seen.length > 200) {
      seen.remove(seen.first);
    }
  }

  Future<void> poll() async {
    if (_polling) return;
    _polling = true;
    try {
      final since = _since;
      final res = await client.notifications(
        since: since == null ? null : since - _overlapSeconds,
      );
      if (!_permissionAsked) {
        _permissionAsked = true;
        unawaited(notifications.requestPermissionWithContext());
      }
      if (since != null) {
        for (final n in res.items) {
          if (!_shown.add(n.id)) continue;
          if (!throttle.allow(
            'perception:${n.kind}:${n.title}:${n.message}',
            otherRepeatWindow,
          )) {
            continue;
          }
          await notifications.showLocal(
            title: n.title,
            body: n.message,
            // Khuôn mặt giả mạo: thông báo khẩn (heads-up + âm thanh).
            urgent: n.kind == 'FACE_SPOOF',
          );
          messengerKey.currentState?.showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 5),
              content: Text('${n.title}\n${n.message}'),
            ),
          );
        }
      }
      _since = res.now;
      if (_shown.length > 200) {
        _shown.remove(_shown.first);
      }
      await _pollGarage();
    } on PerceptionException {
      // Máy chủ camera AI chưa chạy / mất kết nối: thử lại lần sau.
    } catch (_) {
      // Không để lỗi thông báo làm hỏng app.
    } finally {
      _polling = false;
    }
  }
}
