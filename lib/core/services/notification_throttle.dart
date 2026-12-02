import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Chống spam thông báo trên thanh thông báo: cùng một [key] (vd. cùng biển số + cùng kết quả
/// "nghi giả mạo") chỉ được báo 1 lần trong [window]; hết khoảng đó mà vẫn còn sự kiện thì mới báo lại.
///
/// Dùng chung toàn app (Garage, khói / lửa, camera AI, thông báo từ backend).
final notificationThrottleProvider = Provider<NotificationThrottle>(
  (ref) => NotificationThrottle(),
);

class NotificationThrottle {
  NotificationThrottle({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final _last = <String, DateTime>{};

  /// true = được báo (và ghi nhận lần báo này); false = vừa báo trong [window], bỏ qua.
  bool allow(String key, Duration window) {
    final now = _clock();
    final last = _last[key];
    if (last != null && now.difference(last) < window) return false;
    _last[key] = now;
    if (_last.length > 500) {
      _last.removeWhere((_, t) => now.difference(t) > const Duration(hours: 1));
    }
    return true;
  }

  void clear() => _last.clear();
}
