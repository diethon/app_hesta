import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:syna/core/network/network_client.dart';
import 'package:syna/features/authentication/data/mock_auth_repository.dart';
import 'package:syna/features/devices/data/device_providers.dart';
import 'package:syna/features/devices/data/mock_device_repository.dart';
import 'package:syna/features/devices/domain/device.dart';
import 'package:syna/features/devices/presentation/device_detail_screen.dart';
import 'package:syna/features/devices/presentation/widgets/device_artwork.dart';
import 'package:syna/features/devices/presentation/widgets/device_detail_summary.dart';
import 'package:syna/features/devices/presentation/widgets/device_tile_card.dart';
import 'package:syna/features/devices/presentation/widgets/led_rgb_controls.dart';
import 'package:syna/features/devices/presentation/widgets/tv_remote_panel.dart';
import 'package:syna/features/rooms/data/room_providers.dart';
import 'package:syna/l10n/app_localizations.dart';

import '../../support/in_memory_token_storage.dart';

Widget _app(
  Widget child, {
  NetworkClient? client,
  MockDeviceRepository? repository,
}) => ProviderScope(
  overrides: [
    roomsProvider.overrideWith((ref) => const []),
    cloudApiClientProvider.overrideWith((ref) {
      if (client != null) return client;

      final tokens = InMemoryTokenStorage();
      final fallback = NetworkClient(
        baseUrl: 'https://example.invalid',
        enableLogs: false,
        tokenStorage: tokens,
        authRepository: MockAuthRepository(tokens),
        logger: Logger(),
      );
      fallback.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              data: {'result': <String, dynamic>{}},
            ),
          ),
        ),
      );
      ref.onDispose(fallback.dio.close);
      return fallback;
    }),
    devicesControllerProvider.overrideWith(
      (ref) => DevicesController(repository ?? MockDeviceRepository())..load(),
    ),
  ],
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  ),
);

Finder _asset(String name) => find.byWidgetPredicate((widget) {
  if (widget is! Image) return false;
  final provider = widget.image;
  return provider is ResizeImage &&
      provider.imageProvider is AssetImage &&
      (provider.imageProvider as AssetImage).assetName ==
          'assets/images/devices/$name.png';
});

class _SensorRepository extends MockDeviceRepository {
  @override
  Future<List<Map<String, dynamic>>> getDeviceAuditHistory(String id) async => [
    {
      'changedAt': '2026-12-04T10:00:00Z',
      'newState': {'TEMP': '23.5'},
    },
    {
      'changedAt': '2026-12-01T10:00:00Z',
      'newState': {'temperature': 10},
    },
  ];
}

class _GateRepository extends MockDeviceRepository {
  static const gate = Device(
    id: 'test-gate',
    name: 'Test rolling door',
    roomId: 'garage',
    type: DeviceType.lock,
    rawType: 'ROLLING_DOOR',
    status: DeviceStatus.online,
    gateState: 'CLOSED',
    isOn: false,
  );
  final commands = <DeviceCommand>[];

  @override
  Future<List<Device>> getDevices() async => [gate];

  @override
  Future<Device> updateDeviceState(String id, DeviceCommand command) async {
    commands.add(command);
    return gate;
  }
}

void main() {
  testWidgets('room tiles use the web artwork for an active TV', (
    tester,
  ) async {
    const tv = Device(
      id: 'living-tv',
      name: 'Smart TV',
      roomId: 'living-room',
      type: DeviceType.tv,
      rawType: 'SMART_TV',
      status: DeviceStatus.online,
      isOn: true,
    );
    await tester.pumpWidget(
      _app(DeviceMasonryGrid(devices: const [tv], onOpen: (_) {})),
    );
    expect(_asset('tv-on'), findsOneWidget);
  });

  testWidgets('shared device detail uses web artwork', (tester) async {
    await tester.pumpWidget(
      _app(const DeviceDetailScreen(deviceId: 'living-tv')),
    );
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(_asset('tv'), findsOneWidget);
    expect(find.byType(TvRemotePanel), findsOneWidget);
  });

  testWidgets('device detail can use all four web tabs at 320 px', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final periods = <String>[];
    final syncRequests = <String>[];
    final tokens = InMemoryTokenStorage();
    final client = NetworkClient(
      baseUrl: 'https://example.invalid',
      enableLogs: false,
      tokenStorage: tokens,
      authRepository: MockAuthRepository(tokens),
      logger: Logger(),
    );
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final result = switch (options.path) {
            '/api/v1/devices/living-lamp/energy' => {
              'kwh': 1.5,
              'costVnd': 4200,
              'totalOnHours': 3,
            },
            '/api/v1/devices/living-lamp' => {
              'status': 'ONLINE',
              'model': 'Smart Lamp',
              'serialNumber': 'LAMP-001',
            },
            '/api/v1/devices/living-lamp/shadow' => {
              'inSync': false,
              'desiredVersion': 2,
              'reportedVersion': 1,
              'deltaState': {'brightness': 80},
            },
            '/api/v1/devices/living-lamp/shadow/reconcile' => {
              'inSync': true,
              'desiredVersion': 2,
              'reportedVersion': 2,
            },
            _ => throw StateError('Unexpected request: ${options.path}'),
          };
          if (options.path.endsWith('/energy')) {
            periods.add(options.queryParameters['period'] as String);
          }
          if (options.path.contains('/shadow')) {
            syncRequests.add(options.method);
          }
          handler.resolve(
            Response(requestOptions: options, data: {'result': result}),
          );
        },
      ),
    );
    addTearDown(client.dio.close);
    await tester.pumpWidget(
      _app(const DeviceDetailScreen(deviceId: 'living-lamp'), client: client),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Control'), findsOneWidget);
    expect(_asset('light'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'Control layout');

    await tester.tap(find.text('Energy'));
    await tester.pumpAndSettle();
    expect(find.text('1.5 kWh'), findsOneWidget);
    await tester.tap(find.text('7 days'));
    await tester.pumpAndSettle();
    expect(periods, ['30D', '7D']);
    expect(tester.takeException(), isNull, reason: 'Energy layout');

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Xuất Excel'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'History layout');

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Rated wattage'), findsOneWidget);
    expect(find.text('LAMP-001'), findsOneWidget);
    expect(find.text('Xuất Excel'), findsNothing);
    expect(tester.takeException(), isNull, reason: 'Settings layout');

    final sync = find.text('Device sync status');
    final scroll = find.byType(CustomScrollView);
    await tester.dragUntilVisible(
      sync.hitTestable(),
      scroll,
      const Offset(0, -250),
    );
    await tester.tap(sync);
    await tester.pumpAndSettle();
    expect(find.text('brightness'), findsOneWidget);
    final resend = find.text('Resend sync command');
    await tester.dragUntilVisible(
      resend.hitTestable(),
      scroll,
      const Offset(0, -150),
    );
    await tester.tap(resend);
    await tester.pumpAndSettle();
    expect(syncRequests, ['GET', 'POST']);
    expect(find.text('In sync'), findsOneWidget);

    await tester.tap(find.text('Control'));
    await tester.pumpAndSettle();
    expect(find.text('Rated wattage'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide device detail follows Home and Room panel placements', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final header = find.byType(DeviceDetailHeader);
    await tester.pumpWidget(
      _app(const DeviceDetailScreen(deviceId: 'living-dht22')),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(tester.getCenter(header).dx, 500);
    expect(find.text('Status'), findsOneWidget);
    expect(find.text('Energy'), findsNothing);

    await tester.pumpWidget(
      _app(
        const DeviceDetailScreen(
          deviceId: 'living-dht22',
          alignRightOnWide: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(header).right, greaterThan(950));
    expect(tester.getCenter(header).dx, greaterThan(500));
  });

  testWidgets('sensor range filters recorded readings', (tester) async {
    await tester.pumpWidget(
      _app(
        const DeviceDetailScreen(deviceId: 'living-dht22'),
        repository: _SensorRepository(),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Minimum · 23.5 °C'), findsOneWidget);
    await tester.tap(find.text('7 days'));
    await tester.pumpAndSettle();
    expect(find.text('Minimum · 10 °C'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rolling door calibration validates travel time', (tester) async {
    final repository = _GateRepository();
    await tester.binding.setSurfaceSize(const Size(400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        const DeviceDetailScreen(deviceId: 'test-gate'),
        repository: repository,
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Position 0%'), findsOneWidget);
    await tester.tap(find.text('Travel and speed calibration'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '31');
    await tester.tap(find.text('Save').first);
    await tester.pumpAndSettle();
    expect(find.text('Enter 1 to 30'), findsOneWidget);
    expect(repository.commands, isEmpty);
    await tester.enterText(find.byType(TextFormField).first, '4');
    await tester.tap(find.text('Save').first);
    await tester.pumpAndSettle();
    expect(repository.commands.single.customAction, 'SET_OPEN_DURATION');
    expect(repository.commands.single.customParams, {'openDurationMs': 4000});
  });

  testWidgets('LED color presets load and save through device settings', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final tokens = InMemoryTokenStorage();
    final client = NetworkClient(
      baseUrl: 'https://example.invalid',
      enableLogs: false,
      tokenStorage: tokens,
      authRepository: MockAuthRepository(tokens),
      logger: Logger(),
    );
    addTearDown(client.dio.close);
    var saved = <Map<String, dynamic>>[
      {'id': 'green', 'name': 'Web preset', 'hex': '#112233'},
    ];
    var saves = 0;
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.path, '/api/v1/devices/living-led-rgb');
          if (options.method == 'PUT') {
            final settings = (options.data as Map)['settings'] as Map;
            saved = List<Map<String, dynamic>>.from(
              settings['customColors'] as List,
            );
            saves++;
          }
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'result': {
                  'settings': {'customColors': saved},
                },
              },
            ),
          );
        },
      ),
    );
    await tester.pumpWidget(
      _app(
        const SingleChildScrollView(
          child: LedRgbControls(
            device: Device(
              id: 'living-led-rgb',
              name: 'RGB Light',
              roomId: 'living-room',
              type: DeviceType.ledRgb,
              status: DeviceStatus.online,
              isOn: true,
            ),
            accent: Colors.purple,
          ),
        ),
        client: client,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tùy chỉnh'));
    await tester.pumpAndSettle();
    expect(find.text('Web preset'), findsOneWidget);
    final add = find.text('Add color');
    await tester.dragUntilVisible(
      add.hitTestable(),
      find.byType(SingleChildScrollView).first,
      const Offset(0, -200),
    );
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'App preset');
    await tester.enterText(find.byType(TextFormField).at(1), '#4287f5');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saves, 1);
    expect(saved.map((color) => color['name']), ['Web preset', 'App preset']);
    expect(saved.last['rgb'], [66, 135, 245]);
    expect(find.text('App preset'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('moving door and curtain use web state artwork', (tester) async {
    await tester.pumpWidget(
      _app(
        const Column(
          children: [
            DeviceArtwork(
              deviceType: 'DOOR',
              gateState: 'STOPPED',
              isOnline: true,
            ),
            DeviceArtwork(
              deviceType: 'ROLLING_DOOR',
              gateState: 'OPENING',
              isOnline: true,
            ),
            DeviceArtwork(
              deviceType: 'CURTAIN',
              gateState: 'CLOSING',
              isOnline: true,
            ),
          ],
        ),
      ),
    );
    expect(_asset('door-open'), findsOneWidget);
    expect(_asset('rolling-door-open'), findsOneWidget);
    expect(_asset('curtain-closed'), findsOneWidget);
  });
}
