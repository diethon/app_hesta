import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/notification_service.dart';
import '../../notifications/data/notification_providers.dart';
import 'perception_client.dart';

/// Hỏi perception service vài giây / lần và hiện thông báo mới lên thanh thông
/// báo của tablet (+ SnackBar trong app):
/// - Camera giám sát: con xem TV / chơi máy tính quá số phút cho phép.
/// - Camera cửa chính: phát hiện người lạ (khi bật nút "Thông báo người lạ").
///
/// Giữ sống toàn app từ `SynaApp` (giống `notificationsControllerProvider`).
final perceptionAlertWatcherProvider = Provider<PerceptionAlertWatcher>((ref) {
  final watcher = PerceptionAlertWatcher(
    client: ref.watch(perceptionClientProvider),
    notifications: ref.watch(notificationServiceProvider),
    messengerKey: ref.watch(scaffoldMessengerKeyProvider),
  )..start();
  ref.onDispose(watcher.dispose);
  return watcher;
});

class PerceptionAlertWatcher {
  PerceptionAlertWatcher({
    required this.client,
    required this.notifications,
    required this.messengerKey,
    this.interval = const Duration(seconds: 5),
  });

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

  void start() {
    _timer ??= Timer.periodic(interval, (_) => unawaited(poll()));
    unawaited(poll());
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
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
          await notifications.showLocal(title: n.title, body: n.message);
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
    } on PerceptionException {
      // Máy chủ camera AI chưa chạy / mất kết nối: thử lại lần sau.
    } catch (_) {
      // Không để lỗi thông báo làm hỏng app.
    } finally {
      _polling = false;
    }
  }
}
