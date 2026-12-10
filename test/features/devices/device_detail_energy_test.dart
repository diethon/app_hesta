import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:syna/core/network/network_client.dart';
import 'package:syna/features/authentication/data/mock_auth_repository.dart';
import 'package:syna/features/devices/domain/device.dart';
import 'package:syna/features/devices/presentation/widgets/device_detail_energy.dart';
import 'package:syna/features/home/data/home_providers.dart';
import 'package:syna/l10n/app_localizations.dart';

import '../../support/in_memory_token_storage.dart';

void main() {
  testWidgets('Device energy compares home usage for the selected period', (
    tester,
  ) async {
    final tokens = InMemoryTokenStorage();
    final client = NetworkClient(
      baseUrl: 'http://localhost',
      enableLogs: false,
      tokenStorage: tokens,
      authRepository: MockAuthRepository(tokens),
      logger: Logger(),
    );
    addTearDown(() => client.dio.close());
    final requests = <(String, String)>[];
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final period = options.queryParameters['period'] as String;
          requests.add((options.path, period));
          final result = options.path.contains('/devices/')
              ? {
                  'kwh': period == '7D' ? 4 : 12,
                  'costVnd': 10000,
                  'totalOnHours': 14,
                  'wattage': 24,
                  'percentage': 100,
                }
              : {
                  'summary': {'totalKwh': period == '7D' ? 20 : 40},
                };
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              data: {'result': result},
            ),
          );
        },
      ),
    );
    var editRequested = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cloudApiClientProvider.overrideWithValue(client),
          currentHomeIdProvider.overrideWithValue('home-1'),
        ],
        child: MaterialApp(
          locale: const Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: DeviceDetailEnergy(
              device: const Device(
                id: 'device-1',
                name: 'Đèn bàn',
                roomId: 'room-1',
                type: DeviceType.light,
                status: DeviceStatus.online,
                isOn: true,
              ),
              onEditWattage: () => editRequested = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('30%'), findsOneWidget);

    await tester.tap(find.text('7 ngày'));
    await tester.pumpAndSettle();
    expect(requests, contains(('/api/v1/devices/device-1/energy', '7D')));
    expect(requests, contains(('/api/v1/homes/home-1/energy', '7D')));
    expect(find.textContaining('20%'), findsOneWidget);
    expect(find.textContaining('TB ngày'), findsOneWidget);
    await tester.tap(find.text('Sửa công suất định mức'));
    expect(editRequested, isTrue);
  });
}
