import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/storage/app_preferences.dart';
import '../../core/widgets/glass/ambient_background.dart';
import '../../features/ai_assistant/presentation/ai_assistant_screen.dart';
import '../../features/authentication/presentation/auth_controller.dart';
import '../../features/authentication/presentation/auth_state.dart';
import '../../features/authentication/presentation/login_screen.dart';
import '../../features/authentication/presentation/register_screen.dart';
import '../../features/automation/presentation/automation_screen.dart';
import '../../features/automation/presentation/automation_rules_screen.dart';
import '../../features/scene/presentation/scenes_screen.dart';
import '../../features/camera/presentation/camera_screen.dart';
import '../../features/camera_ai/presentation/faces_screen.dart';
import '../../features/camera_ai/presentation/garage_screen.dart';
import '../../features/camera_ai/presentation/screen_monitor_screen.dart';
import '../../features/camera_ai/presentation/study_screen.dart';
import '../../features/devices/presentation/add_device_screen.dart';
import '../../features/devices/presentation/device_detail_screen.dart';
import '../../features/devices/presentation/tv_remote_screen.dart';
import '../../features/groups/presentation/device_groups_screen.dart';
import '../../features/guardian/presentation/guardian_screen.dart';
import '../../features/energy/presentation/energy_screen.dart';
import '../../features/biometrics/presentation/biometric_settings_screen.dart';
import '../../features/gesture/presentation/gesture_settings_screen.dart';
import '../../features/gesture/presentation/gesture_shortcut_screens.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/maintenance/presentation/create_maintenance_screen.dart';
import '../../features/members/presentation/member_access_screen.dart';
import '../../features/members/presentation/members_screen.dart';
import '../../features/maintenance/presentation/maintenance_assistant_screen.dart';
import '../../features/maintenance/presentation/maintenance_detail_screen.dart';
import '../../features/maintenance/presentation/maintenance_list_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/rooms/presentation/room_device.dart';
import '../../features/rooms/presentation/rooms_screen.dart';
import '../../features/security/presentation/security_center_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/splash/presentation/splash_screen.dart';
import 'shell_scaffold.dart';

/// Bảng chi tiết thiết bị mở phía trên cả màn hiện tại và thanh điều hướng.
final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

final routerProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authControllerProvider);
  final onboardingCompleted = ref
      .watch(appPreferencesProvider)
      .onboardingCompleted;

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/splash',
    debugLogDiagnostics: true,
    routes: [
      GoRoute(path: '/', redirect: (context, state) => '/splash'),
      GoRoute(
        name: 'splash',
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        name: 'onboarding',
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        name: 'login',
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        name: 'register',
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        name: 'add-device',
        path: '/add-device',
        builder: (context, state) => const AddDeviceScreen(),
      ),
      GoRoute(
        name: 'tv-remote',
        path: '/remote/:deviceId',
        builder: (context, state) =>
            TvRemoteScreen(deviceId: state.pathParameters['deviceId']!),
      ),
      GoRoute(
        name: 'automation-rules',
        path: '/automation-rules',
        builder: (context, state) => const AutomationRulesScreen(),
      ),
      GoRoute(
        name: 'guardian',
        path: '/guardian',
        builder: (context, state) => const GuardianScreen(),
      ),
      GoRoute(
        name: 'device-groups',
        path: '/groups',
        builder: (context, state) => const DeviceGroupsScreen(),
      ),
      GoRoute(
        name: 'security-center',
        path: '/security',
        builder: (context, state) => AmbientBackground(
          child: SecurityCenterScreen(
            initialTab: state.uri.queryParameters['tab'] == 'anomalies' ? 1 : 0,
          ),
        ),
      ),
      GoRoute(
        name: 'members',
        path: '/members',
        builder: (context, state) =>
            const AmbientBackground(child: MembersScreen()),
        routes: [
          GoRoute(
            name: 'member-access',
            path: ':userId/access',
            builder: (context, state) => AmbientBackground(
              child: MemberAccessScreen(
                userId: state.pathParameters['userId']!,
              ),
            ),
          ),
        ],
      ),
      GoRoute(
        name: 'maintenance',
        path: '/maintenance',
        builder: (context, state) =>
            const AmbientBackground(child: MaintenanceListScreen()),
        routes: [
          GoRoute(
            name: 'maintenance-new',
            path: 'new',
            builder: (context, state) {
              final query = state.uri.queryParameters;
              return AmbientBackground(
                child: CreateMaintenanceScreen(
                  initialDeviceId: query['deviceId'],
                  initialAnomalyId: query['anomalyId'],
                  initialNote: query['note'],
                ),
              );
            },
          ),
          GoRoute(
            name: 'maintenance-assistant',
            path: 'assistant',
            builder: (context, state) => AmbientBackground(
              child: MaintenanceAssistantScreen(
                deviceId: state.uri.queryParameters['deviceId'],
              ),
            ),
          ),
          GoRoute(
            name: 'maintenance-detail',
            path: ':ticketId',
            builder: (context, state) => AmbientBackground(
              child: MaintenanceDetailScreen(
                ticketId: state.pathParameters['ticketId']!,
              ),
            ),
          ),
        ],
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          final path = state.uri.path;
          return ShellScaffold(
            navigationShell: navigationShell,
            dashboardStyle:
                path == '/home' ||
                path.startsWith('/home/devices/') ||
                path == '/energy',
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                name: 'home',
                path: '/home',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: HomeScreen()),
                routes: [
                  GoRoute(
                    name: 'device-detail',
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'devices/:deviceId',
                    pageBuilder: _deviceDetailPage,
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                name: 'rooms',
                path: '/rooms',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: RoomsScreen()),
                routes: [
                  GoRoute(
                    name: 'room-device',
                    path: ':roomId',
                    builder: (context, state) => RoomDeviceScreen(
                      roomId: state.pathParameters['roomId']!,
                    ),
                    routes: [
                      GoRoute(
                        name: 'room-device-detail',
                        parentNavigatorKey: rootNavigatorKey,
                        path: 'devices/:deviceId',
                        pageBuilder: (context, state) => _deviceDetailPage(
                          context,
                          state,
                          alignRightOnWide: true,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                name: 'camera',
                path: '/camera',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: CameraScreen()),
                routes: [
                  GoRoute(
                    name: 'camera-monitor',
                    path: 'monitor',
                    builder: (context, state) => const ScreenMonitorScreen(),
                  ),
                  GoRoute(
                    name: 'camera-study',
                    path: 'study',
                    builder: (context, state) => const StudyScreen(),
                  ),
                  GoRoute(
                    name: 'camera-garage',
                    path: 'garage',
                    builder: (context, state) => const GarageScreen(),
                  ),
                  GoRoute(
                    name: 'camera-faces',
                    path: 'faces',
                    builder: (context, state) => const FacesScreen(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              // Tab "Kịch bản" thay cho tab Trợ lý; màn chat vẫn giữ route.
              GoRoute(
                name: 'scenes',
                path: '/scenes',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: ScenesScreen()),
              ),
              GoRoute(
                name: 'ai-assistant',
                path: '/ai-assistant',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: AiAssistantScreen()),
              ),
              GoRoute(
                name: 'automation',
                path: '/automation',
                builder: (context, state) {
                  final tabStr = state.uri.queryParameters['tab'];
                  final initialTab = tabStr == 'scenes' || tabStr == '1'
                      ? 1
                      : 0;
                  return AutomationScreen(initialTab: initialTab);
                },
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                name: 'energy',
                path: '/energy',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: EnergyScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                name: 'profile',
                path: '/profile',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: ProfileScreen()),
                routes: [
                  GoRoute(
                    name: 'settings',
                    path: 'settings',
                    builder: (context, state) => const SettingsScreen(),
                    routes: [
                      GoRoute(
                        name: 'gesture-settings',
                        path: 'gestures',
                        builder: (context, state) =>
                            const GestureSettingsScreen(),
                      ),
                      GoRoute(
                        name: 'gesture-defaults',
                        path: 'gesture-defaults',
                        builder: (context, state) =>
                            const GestureDefaultsScreen(),
                      ),
                      GoRoute(
                        name: 'biometric-settings',
                        path: 'biometrics',
                        builder: (context, state) =>
                            const BiometricSettingsScreen(),
                      ),
                      GoRoute(
                        name: 'plate-settings',
                        path: 'plates',
                        builder: (context, state) => const GarageScreen(),
                      ),
                    ],
                  ),
                  GoRoute(
                    name: 'notifications',
                    path: 'notifications',
                    builder: (context, state) => const NotificationsScreen(),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
    redirect: (context, state) {
      final location = state.matchedLocation;
      final isOnboardingRoute = location == '/onboarding';
      final isSplashRoute = location == '/splash';
      final authRoutes = {'/login', '/register'};
      final isAuthRoute = authRoutes.contains(location);

      if (authState.status == AuthStatus.checking) {
        return isSplashRoute ? null : '/splash';
      }
      if (!onboardingCompleted) {
        return isOnboardingRoute ? null : '/onboarding';
      }
      if (isSplashRoute || isOnboardingRoute) {
        return authState.isAuthenticated ? '/home' : '/login';
      }
      if (!authState.isAuthenticated && !isAuthRoute) {
        return '/login';
      }
      if (authState.isAuthenticated && isAuthRoute) {
        return '/home';
      }
      return null;
    },
  );
});

CustomTransitionPage<void> _deviceDetailPage(
  BuildContext context,
  GoRouterState state, {
  bool alignRightOnWide = false,
}) {
  final duration = MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 200);
  final deviceId = state.pathParameters['deviceId']!;
  return CustomTransitionPage<void>(
    key: state.pageKey,
    name: state.name,
    restorationId: state.pageKey.value,
    opaque: false,
    transitionDuration: duration,
    reverseTransitionDuration: duration,
    transitionsBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
    child: DeviceDetailScreen(
      key: ValueKey(deviceId),
      deviceId: deviceId,
      alignRightOnWide: alignRightOnWide,
    ),
  );
}
