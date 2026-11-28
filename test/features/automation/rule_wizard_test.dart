import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syna/app/config/app_environment.dart';
import 'package:syna/app/config/providers.dart';
import 'package:syna/core/widgets/studio.dart';
import 'package:syna/features/automation/data/automation_providers.dart';
import 'package:syna/features/automation/presentation/automation_rule_editor_screen.dart';
import 'package:syna/features/home/data/home_providers.dart';
import 'package:syna/features/rooms/data/room_providers.dart';
import 'package:syna/features/scene/data/scene_providers.dart';
import 'package:syna/features/scene/domain/scene.dart';

class _NoScenes extends ScenesListNotifier {
  @override
  Future<List<Scene>> build() async => const [];
}

StudioButton _primary(WidgetTester tester) => tester.widget<StudioButton>(
  find.byWidgetPredicate(
    (w) => w is StudioButton && w.kind == StudioButtonKind.primary,
  ),
);

void main() {
  testWidgets('rule wizard gates each step until it is complete', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appEnvironmentProvider.overrideWithValue(AppEnvironment.development),
          currentHomeIdProvider.overrideWith((ref) => null),
          scenesListProvider.overrideWith(_NoScenes.new),
          roomsProvider.overrideWith((ref) => const []),
          automationGroupsProvider.overrideWith((ref) async => const []),
        ],
        child: const MaterialApp(home: AutomationRuleEditorScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Mẫu giờ hẹn có sẵn 18:00 nên bước "Khi nào" đã đủ.
    await tester.tap(find.text('Bật đèn lúc 18:00'));
    await tester.pumpAndSettle();
    expect(find.text('Khi nào quy tắc sẽ chạy?'), findsOneWidget);
    expect(_primary(tester).onPressed, isNotNull);

    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    expect(find.text('Khi đó, nhà sẽ làm gì?'), findsOneWidget);

    // Nhà không có đèn: hành động chưa có thiết bị, không cho đi tiếp.
    expect(
      find.text('Chọn thiết bị, nhóm hoặc kịch bản cho hành động'),
      findsOneWidget,
    );
    expect(_primary(tester).onPressed, isNull);

    // Quay lại bước 1 bằng thanh bước.
    await tester.tap(find.bySemanticsLabel('Bước 1: Khi nào'));
    await tester.pumpAndSettle();
    expect(find.text('Khi nào quy tắc sẽ chạy?'), findsOneWidget);
  });
}
