import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syna/features/recommendation/data/recommendation_providers.dart';
import 'package:syna/features/recommendation/domain/recommendation_models.dart';
import 'package:syna/features/recommendation/presentation/widgets/top_recommendation_banner.dart';

const _rec = Recommendation(
  id: 'rec-1',
  homeId: 'home-1',
  deviceId: 'ac-1',
  deviceName: 'Điều hòa phòng ngủ của con gái lớn tầng hai',
  roomName: 'Phòng ngủ của con gái lớn tầng hai',
  triggerCondition: RecommendationTrigger(type: 'SCHEDULE', time: '22:30'),
  proposedAction: RecommendationAction(
    deviceId: 'ac-1',
    action: 'TURN_ON',
    parameters: {'temperature': 26, 'mode': 'COOL'},
  ),
  explanation:
      'Gia đình thường bật điều hòa 26°C chế độ làm mát vào khoảng 22:30 mỗi tối trong 14 ngày gần đây',
  confidence: 0.87,
  status: 'PENDING',
);

void main() {
  // Narrowest phone + enlarged text: long room/device names must wrap, not overflow.
  for (final (width, scale) in [(320.0, 1.0), (320.0, 1.3)]) {
    testWidgets('home banner fits ${width.toInt()}px at text scale $scale', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            topRecommendationProvider.overrideWith((ref) async => _rec),
          ],
          child: MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 2400),
                textScaler: TextScaler.linear(scale),
              ),
              child: const Scaffold(
                body: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TopRecommendationBanner(),
                      Text('HEADER_BELOW', key: Key('below')),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final banner = tester.getRect(find.byType(TopRecommendationBanner));
      final below = tester.getRect(find.byKey(const Key('below')));
      expect(banner.bottom <= below.top, isTrue);
      expect(banner.width <= width - 40 + 0.5, isTrue);
    });
  }
}
