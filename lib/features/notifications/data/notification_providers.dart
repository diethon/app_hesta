import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/notification_service.dart';
import '../../../core/services/notification_throttle.dart';
import '../../../core/services/websocket_service.dart';
import '../../authentication/data/auth_providers.dart' show kUseMockData;
import '../../authentication/presentation/auth_controller.dart';
import '../domain/app_notification.dart';
import 'notification_repository.dart';

import '../../home/data/home_providers.dart';
import '../../../core/refresh/app_data_refresh.dart';

/// Key toàn cục để hiện SnackBar thông báo từ bất kỳ màn hình nào.
final scaffoldMessengerKeyProvider =
    Provider<GlobalKey<ScaffoldMessengerState>>(
      (ref) => GlobalKey<ScaffoldMessengerState>(),
    );

/// Giữ alive từ SynaApp để nhận realtime kể cả khi chưa mở màn Notifications.
final notificationsControllerProvider =
    StateNotifierProvider<
      NotificationsController,
      AsyncValue<List<AppNotification>>
    >((ref) {
      final controller = NotificationsController(
        ref.watch(notificationRepositoryProvider),
        notificationService: ref.watch(notificationServiceProvider),
        messengerKey: ref.watch(scaffoldMessengerKeyProvider),
        throttle: ref.watch(notificationThrottleProvider),
      );

      final userId = ref.watch(
        authControllerProvider.select((state) => state.session?.userId),
      );
      final homeId = ref.watch(currentHomeIdProvider);

      if (userId != null) {
        controller.load();
        if (!kUseMockData) {
          final webSocket = ref.watch(notificationWebSocketServiceProvider);
          final subs = <StreamSubscription<dynamic>>[];

          // 1. Nhận thông báo từ topic của home: /topic/homes/{homeId}/events
          if (homeId != null) {
            subs.add(
              webSocket.subscribeJson('/topic/homes/$homeId/events').listen((
                event,
              ) {
                if (event['type'] == 'NOTIFICATION_CREATED') {
                  final data = event['data'];
                  if (data is Map<String, dynamic>) {
                    controller.onRealtime(data);
                  }
                }
              }),
            );
          }

          ref.onDispose(() {
            for (final sub in subs) {
              sub.cancel();
            }
          });

          unawaited(
            ref
                .read(notificationServiceProvider)
                .requestPermissionWithContext(),
          );
        }
      }
      return controller;
    });

class NotificationsController
    extends StateNotifier<AsyncValue<List<AppNotification>>>
    implements PullRefreshable {
  @override
  Future<void> pullRefresh() => load();

  NotificationsController(
    this._repository, {
    required NotificationService notificationService,
    required GlobalKey<ScaffoldMessengerState> messengerKey,
    NotificationThrottle? throttle,
  }) : _notificationService = notificationService,
       _messengerKey = messengerKey,
       _throttle = throttle ?? NotificationThrottle(),
       super(const AsyncValue.loading());

  final NotificationThrottle _throttle;
  final NotificationRepository _repository;
  final NotificationService _notificationService;
  final GlobalKey<ScaffoldMessengerState> _messengerKey;

  Future<void> load() async {
    final next = await AsyncValue.guard(_repository.getNotifications);
    // The provider may be disposed (logout / home switch) while awaiting.
    if (mounted) state = next;
  }

  /// Notification mới từ WebSocket: thêm vào đầu danh sách, hiện notification
  /// trên thanh trạng thái + SnackBar trong app.
  void onRealtime(Map<String, dynamic> json) {
    final AppNotification notification;
    try {
      notification = AppNotification.fromJson(json);
    } catch (_) {
      return;
    }
    final current = state.valueOrNull ?? const <AppNotification>[];
    if (current.any((item) => item.id == notification.id)) {
      return;
    }
    state = AsyncValue.data([notification, ...current]);

    // Backend đánh dấu silent trong giờ yên tĩnh: vẫn thêm vào danh sách, không bật popup.
    if (json['silent'] == true) {
      return;
    }
    // Chống spam: cùng tiêu đề + nội dung (vd. cảnh báo khói lặp lại) chỉ bật lên 1 lần / 2 phút;
    // vẫn có trong danh sách thông báo.
    if (!_throttle.allow(
      'backend:${notification.title}|${notification.body}',
      const Duration(minutes: 2),
    )) {
      return;
    }
    unawaited(
      _notificationService.showLocal(
        title: notification.title,
        body: notification.body,
        // Khói / gas / nhiệt / xâm nhập: kênh cảnh báo khẩn.
        urgent:
            notification.type == 'ANOMALY' ||
            notification.type == 'SECURITY' ||
            json['priority']?.toString().toUpperCase() == 'HIGH',
      ),
    );
    _messengerKey.currentState?.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
        content: Text('${notification.title}\n${notification.body}'),
      ),
    );
  }

  Future<void> markRead(String id) async {
    final current = state.valueOrNull;
    if (current == null) {
      return;
    }
    state = AsyncValue.data([
      for (final item in current)
        item.id == id ? item.copyWith(read: true) : item,
    ]);
    try {
      await _repository.markRead(id);
    } catch (_) {
      // Giữ trạng thái optimistic; lần load sau sẽ đồng bộ lại từ server.
    }
  }

  Future<void> markAllRead() async {
    final current = state.valueOrNull;
    if (current == null) {
      return;
    }
    final unread = current.where((item) => !item.read).toList();
    state = AsyncValue.data([
      for (final item in current) item.copyWith(read: true),
    ]);
    for (final item in unread) {
      try {
        await _repository.markRead(item.id);
      } catch (_) {
        // bỏ qua — đồng bộ lại ở lần load sau
      }
    }
  }
}
