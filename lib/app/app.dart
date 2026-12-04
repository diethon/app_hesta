import 'package:flutter/material.dart';
import 'package:syna/l10n/app_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/widgets/app_pull_to_refresh.dart';
import '../features/camera_ai/data/perception_alerts.dart';
import '../features/notifications/data/notification_providers.dart';
import '../features/security/data/safety_alert_watcher.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';

class SynaApp extends ConsumerWidget {
  const SynaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    // Giữ controller thông báo sống toàn app: nhận WebSocket realtime và hiện
    // notification thanh trạng thái + SnackBar kể cả khi không ở màn Notifications.
    ref.watch(notificationsControllerProvider);
    // Camera AI: con xem TV / chơi máy tính quá giờ, người lạ trước cửa chính
    // -> thông báo trên thanh thông báo của tablet.
    ref.watch(perceptionAlertWatcherProvider);
    // Cảm biến khói / lửa báo động -> thông báo khẩn trên thanh thông báo.
    ref.watch(safetyAlertWatcherProvider);

    return MaterialApp.router(
      title: 'Hesta',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: ref.watch(scaffoldMessengerKeyProvider),
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      // Giao diện "Soft Studio" được thiết kế cho nền sáng.
      themeMode: ThemeMode.light,
      routerConfig: router,
      // Danh sách dọc luôn kéo được + kéo xuống ở đầu trang để tải lại (mọi màn hình).
      scrollBehavior: const AppScrollBehavior(),
      builder: (context, child) =>
          AppPullToRefresh.global(child: child ?? const SizedBox.shrink()),
      locale: const Locale('vi'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
