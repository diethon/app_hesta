import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Controller (StateNotifier) giữ dữ liệu muốn được tải lại khi người dùng kéo trang xuống.
///
/// FutureProvider / AsyncNotifier không cần: [refreshAppData] tự làm mới chúng.
abstract interface class PullRefreshable {
  Future<void> pullRefresh();
}

/// "Tải lại trang": làm mới mọi dữ liệu đang được dùng (provider còn sống trong [container]).
///
/// - FutureProvider / AsyncNotifierProvider (kể cả family, autoDispose): invalidate rồi chờ tải xong.
///   Giao diện vẫn giữ dữ liệu cũ trong lúc tải (AsyncValue giữ giá trị trước) nên không bị nháy.
/// - StateNotifier cài [PullRefreshable]: gọi [PullRefreshable.pullRefresh].
/// - Bỏ qua StreamProvider (WebSocket / kết nối mạng: tự cập nhật, invalidate chỉ làm rớt kết nối) và
///   các provider giữ trạng thái người dùng (StateProvider, StateNotifier khác...).
///
/// Mỗi provider chờ tối đa [timeout]; lỗi của từng provider không làm hỏng cả lượt.
Future<void> refreshAppData(
  ProviderContainer container, {
  Duration timeout = const Duration(seconds: 12),
}) async {
  final tasks = <Future<void>>[];
  for (final element in container.getAllProviderElements().toList()) {
    final origin = element.origin;
    if (origin is StreamProvider || origin is AutoDisposeStreamProvider) {
      continue;
    }
    if (origin is StateNotifierProvider) {
      final notifier = container.read(origin.notifier);
      if (notifier is PullRefreshable) {
        tasks.add(_guard((notifier as PullRefreshable).pullRefresh(), timeout));
      }
      continue;
    }
    if (origin is AutoDisposeStateNotifierProvider) {
      final notifier = container.read(origin.notifier);
      if (notifier is PullRefreshable) {
        tasks.add(_guard((notifier as PullRefreshable).pullRefresh(), timeout));
      }
      continue;
    }
    if (origin is StateProvider || origin is AutoDisposeStateProvider) {
      continue;
    }
    if (origin is ProviderBase<AsyncValue<Object?>>) {
      tasks.add(_invalidateAndWait(container, origin, timeout));
    }
  }
  await Future.wait(tasks);
}

Future<void> _guard(Future<void> task, Duration timeout) async {
  try {
    await task.timeout(timeout);
  } catch (_) {
    // Lỗi / quá giờ của một nguồn dữ liệu: màn hình tự hiện lỗi của nó.
  }
}

Future<void> _invalidateAndWait(
  ProviderContainer container,
  ProviderBase<AsyncValue<Object?>> provider,
  Duration timeout,
) async {
  container.invalidate(provider);
  final done = Completer<void>();
  final sub = container.listen<AsyncValue<Object?>>(provider, (_, next) {
    if (!next.isLoading && !done.isCompleted) done.complete();
  }, fireImmediately: true);
  try {
    await done.future.timeout(timeout);
  } catch (_) {
    // Quá giờ: thôi chờ, dữ liệu sẽ tự hiện khi tải xong.
  } finally {
    sub.close();
  }
}
