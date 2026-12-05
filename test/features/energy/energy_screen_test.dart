import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syna/features/energy/data/energy_providers.dart';
import 'package:syna/features/energy/data/energy_repository.dart';
import 'package:syna/features/energy/data/models/energy_models.dart';
import 'package:syna/features/energy/domain/evn_tier_calculator.dart';
import 'package:syna/features/energy/presentation/energy_screen.dart';
import 'package:syna/l10n/app_localizations.dart';

class _FakeEnergyRepository implements EnergyRepository {
  DemandResponseSettingsModel _settings = const DemandResponseSettingsModel(
    homeId: 'home-test',
    enabled: true,
    peakThresholdWatts: 4000,
    mode: 'AUTO_SHED',
  );

  @override
  Future<EnergyAnalyticsModel> getHomeEnergyAnalytics({
    String? homeId,
    String period = '30D',
  }) async {
    // Return mock analytics directly for testing
    return ApiEnergyRepository.buildMockAnalytics(period);
  }

  @override
  Future<DemandResponseSettingsModel> getDemandResponseSettings({
    String? homeId,
  }) async {
    return _settings;
  }

  @override
  Future<DemandResponseSettingsModel> updateDemandResponseSettings({
    String? homeId,
    required DemandResponseSettingsModel settings,
  }) async {
    _settings = settings;
    return _settings;
  }

  @override
  Future<DemandResponseEvaluationModel> evaluateDemandResponse({
    String? homeId,
    double? simulatedWatts,
  }) async {
    final watts = simulatedWatts ?? 2400.0;
    final excess = (watts - _settings.peakThresholdWatts).clamp(
      0.0,
      double.infinity,
    );
    return DemandResponseEvaluationModel(
      totalCurrentWatts: watts,
      peakThresholdWatts: _settings.peakThresholdWatts,
      excessWatts: excess,
      status: excess > 0 ? 'PEAK_SHEDDING_EXECUTED' : 'NORMAL',
      sheddedDevices: excess > 0 ? const ['Smart LED RGB Strip'] : const [],
      wattsSaved: excess > 0 ? 1500 : 0,
      message: excess > 0
          ? 'Đã tự động cắt tải bảo vệ!'
          : 'Công suất trong ngưỡng an toàn.',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Energy overview and protection work at 320 dp', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          energyRepositoryProvider.overrideWithValue(_FakeEnergyRepository()),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('vi'),
          home: EnergyScreen(),
        ),
      ),
    );

    // Initial pump to load data
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('Tiêu thụ điện năng'), findsOneWidget);
    expect(find.text('Tổng quan & Hóa đơn'), findsOneWidget);
    expect(find.text('Bảo vệ quá tải'), findsOneWidget);
    expect(find.text('24 Giờ'), findsOneWidget);
    expect(find.text('7 Ngày'), findsOneWidget);
    expect(find.text('Tháng Này'), findsOneWidget);
    expect(find.text('Điện năng tiêu thụ'), findsOneWidget);
    expect(find.text('Tiền điện tạm tính'), findsOneWidget);
    expect(find.text('Dự báo cuối tháng'), findsOneWidget);
    expect(find.text('Trung bình & đỉnh mốc'), findsOneWidget);
    expect(find.text('Bậc thang EVN'), findsOneWidget);
    expect(find.text('Theo thiết bị'), findsOneWidget);
    expect(find.text('Theo phòng'), findsOneWidget);
    expect(find.text('Bảo vệ quá tải & cắt tải đỉnh'), findsNothing);

    // Tap on 7 Ngày segment
    await tester.tap(find.text('7 Ngày'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('Biểu đồ tiêu thụ 7 ngày'), findsOneWidget);
    final month = ApiEnergyRepository.buildMockAnalytics('30D').summary;
    expect(
      find.text('Tích lũy tháng này: ${formatKwh(month.totalKwh)} kWh'),
      findsOneWidget,
    );

    await tester.tap(find.text('Bảo vệ quá tải'));
    await tester.pumpAndSettle();
    expect(find.text('7 Ngày'), findsNothing);
    expect(find.text('Bảo vệ quá tải & cắt tải đỉnh'), findsOneWidget);
    expect(find.text('Lưu Hạn Mức'), findsOneWidget);

    final preset = find.widgetWithText(ChoiceChip, '3.0 kW');
    await tester.ensureVisible(preset);
    await tester.tap(preset);
    await tester.pumpAndSettle();
    final overview = find.text('Tổng quan & Hóa đơn');
    await tester.ensureVisible(overview);
    await tester.tap(overview);
    await tester.pumpAndSettle();
    expect(find.text('Biểu đồ tiêu thụ 7 ngày'), findsOneWidget);

    await tester.tap(find.text('Bảo vệ quá tải'));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(preset).selected, isTrue);

    final testBtn = find.text('Thử 5.5 kW');
    await tester.ensureVisible(testBtn);
    await tester.pumpAndSettle();
    await tester.tap(testBtn);
    await tester.pumpAndSettle();

    expect(find.text('Đã tự động cắt tải bảo vệ!'), findsAtLeastNWidgets(1));
    expect(
      find.text('Công suất đo: 5500W / Ngưỡng: 4000W • Đã hạ: -1500W'),
      findsOneWidget,
    );
    expect(find.text('Smart LED RGB Strip'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
