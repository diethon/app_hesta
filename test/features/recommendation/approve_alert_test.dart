import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syna/app/config/app_environment.dart';
import 'package:syna/app/config/providers.dart';
import 'package:syna/features/automation/data/automation_providers.dart';
import 'package:syna/features/automation/presentation/automation_screen.dart';
import 'package:syna/features/home/data/home_providers.dart';
import 'package:syna/features/rooms/data/room_providers.dart';
import 'package:syna/features/scene/data/scene_providers.dart';
import 'package:syna/features/scene/domain/scene.dart';
import 'package:syna/features/recommendation/data/recommendation_providers.dart';
import 'package:syna/features/recommendation/domain/recommendation_models.dart';
import 'package:syna/features/recommendation/presentation/recommendations_screen.dart';
import 'package:syna/features/recommendation/presentation/widgets/top_recommendation_banner.dart';

const _rec = Recommendation(
  id: 'rec-1',
  homeId: 'home-1',
  deviceId: 'light-1',
  deviceName: 'Đèn ngủ',
  triggerCondition: RecommendationTrigger(type: 'SCHEDULE', time: '23:00'),
  proposedAction: RecommendationAction(deviceId: 'light-1', action: 'TURN_OFF'),
  explanation: 'Thói quen tắt đèn lúc 23:00',
  confidence: 0.9,
  status: 'PENDING',
);

class _FakeRecs extends RecommendationsListNotifier {
  @override
  Future<List<Recommendation>> build() async => [_rec];

  @override
  Future<bool> approve(String id) async {
    state = AsyncValue.data([_rec.copyWith(status: 'ACCEPTED')]);
    return true;
  }
}

class _NoScenes extends ScenesListNotifier {
  @override
  Future<List<Scene>> build() async => const [];
}

void main() {
  testWidgets('approving a recommendation shows a success alert', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [recommendationsListProvider.overrideWith(_FakeRecs.new)],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: RecommendationsScreen(isEmbedded: true),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tạo quy tắc'));
    await tester.pumpAndSettle();
    expect(find.text('Tạo quy tắc tự động?'), findsOneWidget);
    await tester.tap(find.text('Tạo quy tắc').last);
    await tester.pumpAndSettle();

    expect(find.text('Thành công'), findsOneWidget);
    expect(find.text('Đã tạo quy tắc tự động từ gợi ý này.'), findsOneWidget);
  });

  testWidgets('approving inside the automation hub shows a success alert', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [recommendationsListProvider.overrideWith(_FakeRecs.new)],
        child: const MaterialApp(home: AutomationScreen(initialTab: 2)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tạo quy tắc'));
    await tester.pumpAndSettle();
    expect(find.text('Tạo quy tắc tự động?'), findsOneWidget);
    await tester.tap(find.text('Tạo quy tắc').last);
    await tester.pumpAndSettle();

    expect(find.text('Thành công'), findsOneWidget);
  });

  testWidgets('home banner looks like the web and opens a pre-filled rule', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          recommendationsListProvider.overrideWith(_FakeRecs.new),
          topRecommendationProvider.overrideWith((ref) async => _rec),
          // The rule editor opened by "Chi tiết" needs these.
          appEnvironmentProvider.overrideWithValue(AppEnvironment.development),
          currentHomeIdProvider.overrideWith((ref) => null),
          scenesListProvider.overrideWith(_NoScenes.new),
          roomsProvider.overrideWith((ref) => const []),
          automationGroupsProvider.overrideWith((ref) async => const []),
        ],
        child: const MaterialApp(
          home: Scaffold(body: TopRecommendationBanner()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AI SPOTLIGHT'), findsOneWidget);
    expect(find.text('90% Tin cậy'), findsOneWidget);
    for (final label in ['Chi tiết', 'Bỏ qua', 'Từ chối', 'Áp dụng']) {
      expect(find.text(label), findsOneWidget);
    }

    await tester.tap(find.text('Chi tiết'));
    await tester.pumpAndSettle();
    expect(find.text('Tắt Đèn ngủ 23:00'), findsWidgets);
  });

  testWidgets('applying from the home banner confirms then alerts', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          recommendationsListProvider.overrideWith(_FakeRecs.new),
          topRecommendationProvider.overrideWith((ref) async => _rec),
        ],
        child: const MaterialApp(
          home: Scaffold(body: TopRecommendationBanner()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Áp dụng'));
    await tester.pumpAndSettle();
    expect(find.text('Áp dụng thói quen này?'), findsOneWidget);
    await tester.tap(find.text('Áp dụng').last);
    await tester.pumpAndSettle();

    expect(
      find.text('Đã tạo lịch tự động hóa thành công từ gợi ý thông minh!'),
      findsOneWidget,
    );
    expect(find.text('AI SPOTLIGHT'), findsNothing);
  });
}
