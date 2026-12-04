import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syna/core/widgets/studio.dart';
import 'package:syna/features/scene/data/scene_providers.dart';
import 'package:syna/features/scene/domain/scene.dart';
import 'package:syna/features/scene/presentation/scene_editor_screen.dart';
import 'package:syna/features/scene/presentation/scenes_screen.dart';

final _pendingRun = Completer<String?>();
var _runCalls = 0;

class _SlowRunScenes extends ScenesListNotifier {
  @override
  Future<List<Scene>> build() async => const [
    Scene(
      id: 'sc-1',
      homeId: 'home-1',
      name: 'Chúc ngủ ngon',
      icon: 'moon',
      enabled: true,
      actions: [
        SceneAction(
          id: 'act-1',
          targetDeviceId: 'light-1',
          targetDeviceName: 'Đèn ngủ',
          action: 'TURN_OFF',
          order: 0,
        ),
      ],
    ),
  ];

  @override
  Future<String?> executeScene(String sceneId) {
    _runCalls++;
    return _pendingRun.future;
  }
}

StudioButton _runButton(WidgetTester tester) =>
    tester.widget<StudioButton>(find.byType(StudioButton).first);

void main() {
  testWidgets('run button stays locked until the server answers', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [scenesListProvider.overrideWith(_SlowRunScenes.new)],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: ScenesScreen(isEmbedded: true)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final runButton = find.byType(StudioButton).first;
    await tester.tap(runButton);
    // Haptic feedback is a real platform call; let it finish.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    expect(_runButton(tester).loading, isTrue);

    // A second tap while waiting neither re-runs nor falls through to the editor.
    await tester.tap(runButton, warnIfMissed: false);
    await tester.pump();
    expect(_runCalls, 1);
    expect(find.byType(SceneEditorScreen), findsNothing);

    _pendingRun.complete(null);
    await tester.pumpAndSettle();
    expect(_runButton(tester).loading, isFalse);
    await tester.pump(studioAlertDuration); // result alert and "Xong" badge
    await tester.pumpAndSettle();
  });
}
