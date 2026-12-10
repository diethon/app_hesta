import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syna/app/config/app_environment.dart';
import 'package:syna/app/config/providers.dart';
import 'package:syna/app/theme/app_theme.dart';
import 'package:syna/core/services/backend_resolver.dart';
import 'package:syna/features/authentication/data/auth_providers.dart';
import 'package:syna/features/authentication/data/mock_auth_repository.dart';
import 'package:syna/features/camera/data/camera_providers.dart';
import 'package:syna/features/camera/data/mock_camera_repository.dart';
import 'package:syna/features/camera_ai/data/perception_client.dart';
import 'package:syna/features/camera_ai/domain/perception_models.dart';
import 'package:syna/features/devices/data/device_providers.dart';
import 'package:syna/features/devices/data/mock_device_repository.dart';
import 'package:syna/features/devices/domain/device.dart';
import 'package:syna/features/energy/data/energy_repository.dart';
import 'package:syna/features/groups/data/device_group_providers.dart';
import 'package:syna/features/groups/data/mock_device_group_repository.dart';
import 'package:syna/features/home/presentation/home_screen.dart';
import 'package:syna/features/home/presentation/widgets/home_energy_card.dart';
import 'package:syna/features/rooms/data/room_providers.dart';
import 'package:syna/features/rooms/domain/room.dart';
import 'package:syna/l10n/app_localizations.dart';

import '../../support/in_memory_token_storage.dart';

class _OfflineResolver implements BackendResolver {
  @override
  Future<ConnectionMode> resolve() async => ConnectionMode.offline;
}

Future<void> _pumpHome(WidgetTester tester, double width) async {
  await tester.binding.setSurfaceSize(Size(width, 1500));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final deviceRepository = MockDeviceRepository();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appEnvironmentProvider.overrideWithValue(AppEnvironment.development),
        authRepositoryProvider.overrideWithValue(
          MockAuthRepository(InMemoryTokenStorage()),
        ),
        backendResolverProvider.overrideWithValue(_OfflineResolver()),
        cameraRepositoryProvider.overrideWithValue(MockCameraRepository()),
        aiCamerasProvider.overrideWith(
          (ref) async => AiCameraList.fromJson(const {}),
        ),
        deviceRepositoryProvider.overrideWithValue(deviceRepository),
        devicesControllerProvider.overrideWith(
          (ref) => DevicesController(deviceRepository)..load(),
        ),
        deviceGroupRepositoryProvider.overrideWithValue(
          MockDeviceGroupRepository(),
        ),
        roomsProvider.overrideWith(
          (ref) => const [
            Room(
              id: 'living-room',
              name: 'Phòng khách',
              deviceCount: 8,
              activeCount: 5,
              temperature: 26,
            ),
            Room(
              id: 'kitchen',
              name: 'Bếp',
              deviceCount: 1,
              activeCount: 1,
              temperature: 24,
            ),
            Room(
              id: 'office',
              name: 'Phòng làm việc',
              deviceCount: 1,
              activeCount: 1,
              temperature: 24,
            ),
          ],
        ),
        homeEnergyProvider.overrideWith(
          (ref, period) async => ApiEnergyRepository.buildMockAnalytics(period),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: const HomeScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _section(String key) => find.byKey(ValueKey(key));

void main() {
  testWidgets('Home stacks the web sections in order on a narrow screen', (
    tester,
  ) async {
    await _pumpHome(tester, 320);

    final tops = [
      for (final key in [
        'home-rooms',
        'home-devices',
        'home-scenes',
        'home-camera-preview',
        'home-energy',
        'home-activity',
      ])
        tester.getTopLeft(_section(key)).dy,
    ];
    expect(tops, orderedEquals([...tops]..sort()));
    expect(tops.toSet(), hasLength(tops.length));
    expect(find.widgetWithText(ChoiceChip, 'Tất cả phòng'), findsOneWidget);
  });

  testWidgets('Home loads the camera preview and lets the user pause it', (
    tester,
  ) async {
    await _pumpHome(tester, 320);

    expect(find.text('Chưa có camera'), findsOneWidget);
    await tester.tap(find.byTooltip('Dừng xem trực tiếp'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có camera'), findsNothing);

    await tester.tap(find.byTooltip('Xem trực tiếp'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có camera'), findsOneWidget);
  });

  testWidgets(
    'Home pairs camera with rooms and devices with energy when wide',
    (tester) async {
      await _pumpHome(tester, 1120);

      final camera = tester.getTopLeft(_section('home-camera-preview'));
      final rooms = tester.getTopLeft(_section('home-rooms'));
      final devices = tester.getTopLeft(_section('home-devices'));
      final energy = tester.getTopLeft(_section('home-energy'));
      expect(rooms.dy, camera.dy);
      expect(rooms.dx, greaterThan(camera.dx));
      expect(energy.dy, devices.dy);
      expect(energy.dx, greaterThan(devices.dx));

      Finder device(String name) => find.descendant(
        of: _section('home-devices'),
        matching: find.text(name),
      );

      expect(device('Living Room Lamp'), findsOneWidget);
      expect(device('Gas Sensor MQ-135'), findsNothing);
      await tester.tap(
        find.descendant(
          of: _section('home-rooms'),
          matching: find.text('Bếp'),
        ),
      );
      await tester.pumpAndSettle();
      expect(device('Living Room Lamp'), findsNothing);
      expect(device('Gas Sensor MQ-135'), findsNothing);
      expect(device('Kitchen Speaker'), findsOneWidget);

      await tester.tap(find.text('Phòng làm việc'));
      await tester.pumpAndSettle();
      expect(
        device('Phòng đã chọn chưa có thiết bị yêu thích.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Tất cả phòng'));
      await tester.pumpAndSettle();
      expect(device('Living Room Lamp'), findsOneWidget);

      final showAll = find.descendant(
        of: _section('home-devices'),
        matching: find.text('Xem tất cả'),
      );
      await tester.ensureVisible(showAll);
      await tester.tap(showAll);
      await tester.pumpAndSettle();
      expect(find.text('Gas Sensor MQ-135'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      final showActivity = find.descendant(
        of: _section('home-activity'),
        matching: find.text('Xem tất cả'),
      );
      await tester.ensureVisible(showActivity);
      await tester.tap(showActivity);
      await tester.pumpAndSettle();
      expect(find.text('Gas Sensor MQ-135'), findsOneWidget);
    },
  );

  testWidgets('Home quick power turns off active lights only', (tester) async {
    await _pumpHome(tester, 320);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    bool isLight(Device device) =>
        device.type == DeviceType.light || device.type == DeviceType.ledRgb;
    final before = container.read(devicesControllerProvider).requireValue;
    final activeLights = before.where(isLight).where((d) => d.isOn).length;
    expect(activeLights, greaterThan(0));

    await tester.tap(find.byTooltip('Tắt $activeLights đèn'));
    await tester.pumpAndSettle();

    final after = container.read(devicesControllerProvider).requireValue;
    expect(after.where(isLight).where((d) => d.isOn), isEmpty);
    expect(
      after.where((d) => !isLight(d)).map((d) => d.isOn),
      orderedEquals(before.where((d) => !isLight(d)).map((d) => d.isOn)),
    );
  });
}
