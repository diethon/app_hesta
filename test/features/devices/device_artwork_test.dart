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
import 'package:syna/features/rooms/data/room_providers.dart';
import 'package:syna/l10n/app_localizations.dart';

import '../../support/in_memory_token_storage.dart';

Widget _app(Widget child, {NetworkClient? client}) => ProviderScope(
  overrides: [
    roomsProvider.overrideWith((ref) => const []),
    if (client != null) cloudApiClientProvider.overrideWithValue(client),
    devicesControllerProvider.overrideWith(
      (ref) => DevicesController(MockDeviceRepository())..load(),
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
  });

  testWidgets('device detail can use all four web tabs at 320 px', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final periods = <String>[];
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
          expect(options.path, '/api/v1/devices/living-lamp/energy');
          periods.add(options.queryParameters['period'] as String);
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'result': {'kwh': 1.5, 'costVnd': 4200, 'totalOnHours': 3},
              },
            ),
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

    await tester.tap(find.text('Energy'));
    await tester.pumpAndSettle();
    expect(find.text('1.5 kWh'), findsOneWidget);
    await tester.tap(find.text('7 days'));
    await tester.pumpAndSettle();
    expect(periods, ['30D', '7D']);

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Xuất Excel'), findsOneWidget);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Rated wattage'), findsOneWidget);
    expect(find.text('Xuất Excel'), findsNothing);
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
