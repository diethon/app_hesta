import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syna/core/exceptions/app_exception.dart';
import 'package:syna/features/gesture/data/gesture_providers.dart';
import 'package:syna/features/gesture/data/mock_gesture_repository.dart';
import 'package:syna/features/gesture/data/models/gesture_dto.dart';
import 'package:syna/features/gesture/domain/gesture_models.dart';
import 'package:syna/features/gesture/presentation/gesture_settings_screen.dart';
import 'package:syna/features/home/data/home_providers.dart';

void main() {
  group('GestureDto', () {
    test('parses catalog, shortcuts and targets', () {
      final catalog = GestureDto.catalogFromJson({
        'gestures': [
          {
            'code': 'HAND_HEART',
            'nameVi': 'Tạo hình trái tim',
            'category': 'STATIC_TWO_HAND',
            'hands': ['BOTH'],
          },
          {
            'code': 'FIST',
            'nameVi': 'Nắm tay',
            'category': 'STATIC_ONE_HAND',
            'hands': ['RIGHT', 'LEFT'],
          },
          {'code': 'ROCK', 'nameVi': 'Dấu Rock', 'category': 'STATIC_ONE_HAND'},
        ],
        'deviceTypes': [
          {'code': 'CURTAIN', 'nameVi': 'Rèm', 'selectGesture': 'OPEN_PALM'},
        ],
        'defaults': [
          {
            'context': 'GLOBAL',
            'hand': 'LEFT',
            'gesture': 'OPEN_PALM',
            'action': 'SELECT_TYPE',
            'actionNameVi': 'Chọn loại thiết bị',
            'target': 'CURTAIN',
          },
        ],
        'defaultGestureKeys': ['LEFT:OPEN_PALM'],
        'shortcutActions': [
          {
            'code': 'RUN_SCENE',
            'nameVi': 'Chạy kịch bản',
            'targetKind': 'SCENE',
          },
        ],
      });
      expect(catalog.gesture('HAND_HEART')!.hands, [kHandBoth]);
      expect(catalog.selectLabel('CURTAIN'), 'Tay trái 5 ngón');
      expect(catalog.defaultGestureKeys, {'LEFT:OPEN_PALM'});
      expect(
        catalog.shortcutActions.single.targetKind,
        GestureTargetKind.scene,
      );
      expect(
        catalog.describeGesture(kHandCombo, 'FIST+ROCK'),
        'Nắm tay (trái) + Dấu Rock (phải)',
      );
      expect(
        catalog.describeGesture(kHandBoth, 'HAND_HEART'),
        'Tạo hình trái tim · hai tay',
      );

      final home = GestureDto.shortcutsFromJson({
        'homeId': 'h1',
        'canEdit': false,
        'shortcuts': [
          {
            'gesture': 'FIST+ROCK',
            'hand': 'COMBO',
            'action': 'RUN_SCENE',
            'target': 's1',
            'targetName': 'Xem phim',
          },
          {'gesture': 'ROCK', 'action': 'SELECT_DEVICE', 'target': 'd1'},
          {'gesture': 'BROKEN', 'action': 'RUN_SCENE'},
        ],
      });
      expect(home.canEdit, isFalse);
      expect(home.shortcuts.map((s) => s.key), [
        'COMBO:FIST+ROCK',
        'RIGHT:ROCK',
      ]);
      expect(home.shortcuts.first.targetName, 'Xem phim');

      final targets = GestureDto.targetsFromJson({
        'devices': [
          {
            'id': 'd1',
            'name': 'Quạt 2',
            'gestureType': 'FAN',
            'defaultDevice': false,
          },
          {
            'id': 'd2',
            'name': 'Đèn',
            'gestureType': 'LIGHT',
            'defaultDevice': true,
          },
          {'id': 'x', 'name': 'Cảm biến', 'gestureType': null},
        ],
        'scenes': [
          {'id': 's1', 'name': 'Xem phim'},
        ],
        'groups': [],
      });
      expect(targets.devices.map((d) => d.defaultDevice), [false, true]);
      expect(targets.nameOf(GestureTargetKind.scene, 's1'), 'Xem phim');
    });

    test('builds the PUT request body', () {
      expect(
        GestureDto.saveRequest(const [
          GestureShortcut(
            hand: kHandLeft,
            gesture: 'ROCK',
            action: 'SELECT_DEVICE',
            target: 'd1',
          ),
          GestureShortcut(
            hand: kHandCombo,
            gesture: 'FIST+ROCK',
            action: 'GROUP_OFF',
            target: 'g1',
          ),
        ]),
        {
          'shortcuts': [
            {
              'gesture': 'ROCK',
              'hand': 'LEFT',
              'action': 'SELECT_DEVICE',
              'target': 'd1',
            },
            {
              'gesture': 'FIST+ROCK',
              'hand': 'COMBO',
              'action': 'GROUP_OFF',
              'target': 'g1',
            },
          ],
        },
      );
    });
  });

  group('GestureSettingsController', () {
    ProviderContainer container(MockGestureRepository repo) {
      final c = ProviderContainer(
        overrides: [
          gestureRepositoryProvider.overrideWithValue(repo),
          currentHomeIdProvider.overrideWithValue('home-1'),
        ],
      );
      addTearDown(c.dispose);
      // Keep the autoDispose provider alive for the whole test.
      final sub = c.listen(gestureSettingsControllerProvider, (_, _) {});
      addTearDown(sub.close);
      return c;
    }

    Future<GestureSettingsState> loaded(ProviderContainer c) async {
      await c.read(gestureSettingsControllerProvider.notifier).load();
      return c.read(gestureSettingsControllerProvider);
    }

    GestureDeviceTarget device(GestureSettingsState s, String id) =>
        s.targets.devices.firstWhere((d) => d.id == id);

    test('default devices show their default gesture', () async {
      final state = await loaded(container(MockGestureRepository()));
      expect(state.canEdit, isTrue);
      expect(
        state.defaultGestureFor(device(state, 'dev-light-bed')),
        'Tay trái 1 ngón · tay phải hình chữ L để đổi đèn',
      );
      expect(
        state.defaultGestureFor(device(state, 'dev-tv-living')),
        'Tay trái 5 ngón',
      );
      expect(
        state.defaultGestureFor(device(state, 'dev-curtain-living')),
        'Tay trái 4 ngón',
      );
      // 4 ngón is now the curtain: the rolling door is reached with a shortcut
      expect(
        state.defaultGestureFor(device(state, 'dev-rolling-door')),
        isNull,
      );
      // The water pump has no finger: it gets a shortcut like any non-default device
      expect(state.defaultGestureFor(device(state, 'dev-pump')), isNull);
      expect(state.defaultGestureFor(device(state, 'dev-fan-bed')), isNull);
    });

    test('default and system gestures are blocked', () async {
      final state = await loaded(container(MockGestureRepository()));
      expect(state.blockedReason(kHandLeft, 'POINTING'), 'Mặc định: chọn Đèn');
      expect(state.blockedReason(kHandLeft, 'OPEN_PALM'), 'Mặc định: chọn TV');
      expect(
        state.blockedReason(kHandLeft, 'SHAKA'),
        'Mặc định: 2 tay SHAKA để bật/tắt điều khiển cử chỉ',
      );
      expect(
        state.blockedReason(kHandLeft, 'FOUR_FINGERS'),
        'Mặc định: chọn Rèm',
      );
      expect(
        state.blockedReason(kHandRight, 'SWIPE_RIGHT'),
        'Mặc định: điều khiển thiết bị',
      );
      expect(
        state.blockedReason(kHandRight, 'MOVE_UP'),
        'Mặc định: chỉnh độ sáng',
      );
      expect(state.blockedReason(kHandRight, 'OK_SIGN'), 'Cử chỉ hệ thống');
      expect(
        state.blockedReason(kHandCombo, 'POINTING+ROCK'),
        'Mặc định: chọn Đèn',
      );
      expect(state.blockedReason(kHandRight, 'ROCK'), isNull);
      expect(state.blockedReason(kHandLeft, 'FIST'), isNull);
      expect(state.blockedReason(kHandBoth, 'HAND_HEART'), isNull);
    });

    test('assign, reassign, conflicts, remove and reset', () async {
      final c = container(MockGestureRepository());
      final notifier = c.read(gestureSettingsControllerProvider.notifier);
      await loaded(c);

      expect(
        await notifier.assign(
          action: 'SELECT_DEVICE',
          target: 'dev-fan-bed',
          hand: kHandLeft,
          gesture: 'ROCK',
        ),
        isTrue,
      );
      var state = c.read(gestureSettingsControllerProvider);
      final fan = state.shortcutFor('SELECT_DEVICE', 'dev-fan-bed')!;
      expect(state.describe(fan), 'Dấu Rock · tay trái');
      expect(fan.targetName, 'Quạt phòng ngủ');
      // The same gesture is now taken for other targets, but free for the fan itself
      expect(
        state.blockedReason(
          kHandLeft,
          'ROCK',
          action: 'RUN_SCENE',
          target: 'scene-movie',
        ),
        'Đang dùng cho Quạt phòng ngủ',
      );
      expect(
        state.blockedReason(
          kHandLeft,
          'ROCK',
          action: 'SELECT_DEVICE',
          target: 'dev-fan-bed',
        ),
        isNull,
      );
      // A combo using LEFT:ROCK is blocked too
      expect(
        state.blockedReason(kHandCombo, 'ROCK+PINKY_UP'),
        startsWith('Một cử chỉ đã là phím tắt'),
      );

      // Reassigning replaces the previous gesture of the fan
      await notifier.assign(
        action: 'SELECT_DEVICE',
        target: 'dev-fan-bed',
        hand: kHandBoth,
        gesture: 'HAND_HEART',
      );
      state = c.read(gestureSettingsControllerProvider);
      expect(state.shortcuts.map((s) => s.key), ['BOTH:HAND_HEART']);

      await notifier.assign(
        action: 'GROUP_OFF',
        target: 'group-floor1',
        hand: kHandCombo,
        gesture: 'FIST+ROCK',
      );
      state = c.read(gestureSettingsControllerProvider);
      expect(
        state.blockedReason(kHandLeft, 'FIST'),
        'Đã dùng trong cử chỉ kết hợp của Đèn tầng 1',
      );
      expect(state.blockedReason(kHandLeft, 'ROCK'), isNull);

      expect(await notifier.remove('SELECT_DEVICE', 'dev-fan-bed'), isTrue);
      expect(
        c.read(gestureSettingsControllerProvider).shortcuts.single.key,
        'COMBO:FIST+ROCK',
      );

      expect(await notifier.resetAll(), isTrue);
      expect(c.read(gestureSettingsControllerProvider).shortcuts, isEmpty);
    });

    test(
      'server rejection keeps the previous shortcuts and shows the message',
      () async {
        final c = container(MockGestureRepository());
        final notifier = c.read(gestureSettingsControllerProvider.notifier);
        await loaded(c);

        expect(
          await notifier.assign(
            action: 'SELECT_DEVICE',
            target: 'dev-light-bed',
            hand: kHandRight,
            gesture: 'ROCK',
          ),
          isFalse,
        );
        final state = c.read(gestureSettingsControllerProvider);
        expect(state.shortcuts, isEmpty);
        expect(state.errorMessage, 'Đèn ngủ đã có cử chỉ mặc định');
      },
    );

    test('members cannot edit', () async {
      final c = container(MockGestureRepository(canEdit: false));
      final notifier = c.read(gestureSettingsControllerProvider.notifier);
      await loaded(c);

      expect(
        await notifier.assign(
          action: 'RUN_SCENE',
          target: 'scene-movie',
          hand: kHandRight,
          gesture: 'ROCK',
        ),
        isFalse,
      );
      expect(c.read(gestureSettingsControllerProvider).canEdit, isFalse);
      expect(await notifier.resetAll(), isFalse);
    });

    test('parses gesture settings and the gestureEnabled flag', () {
      final settings = GestureDto.settingsFromJson({
        'canEdit': true,
        'idleTimeoutSeconds': 30,
        'disabledDeviceIds': ['d1'],
      });
      expect(settings.idleTimeoutSeconds, 30);
      expect(settings.disabledDeviceIds, {'d1'});
      expect(
        GestureDto.settingsFromJson(const {}).idleTimeoutSeconds,
        GestureSettings.defaultIdleTimeoutSeconds,
      );
      expect(GestureDto.settingsRequest(idleTimeoutSeconds: 0), {
        'idleTimeoutSeconds': 0,
      });
      expect(GestureDto.settingsRequest(disabledDeviceIds: {'d1'}), {
        'disabledDeviceIds': ['d1'],
      });
      final targets = GestureDto.targetsFromJson({
        'devices': [
          {'id': 'a', 'gestureType': 'LIGHT', 'gestureEnabled': false},
          {'id': 'b', 'gestureType': 'LIGHT'},
        ],
      });
      expect(targets.devices.map((d) => d.gestureEnabled), [false, true]);
      expect(idleTimeoutLabel(0), 'Không tự tắt');
      expect(idleTimeoutLabel(30), '30 giây');
      expect(idleTimeoutLabel(120), '2 phút');
    });

    test('idle timeout is saved', () async {
      final c = container(MockGestureRepository());
      final notifier = c.read(gestureSettingsControllerProvider.notifier);
      final state = await loaded(c);
      expect(
        state.settings.idleTimeoutSeconds,
        GestureSettings.defaultIdleTimeoutSeconds,
      );
      expect(await notifier.setIdleTimeout(30), isTrue);
      expect(
        c.read(gestureSettingsControllerProvider).settings.idleTimeoutSeconds,
        30,
      );
    });

    test(
      'speaker announcements: parsed, saved and kept by other changes',
      () async {
        expect(
          GestureDto.settingsFromJson(const {}).speakerAnnouncements,
          isTrue,
        );
        expect(
          GestureDto.settingsFromJson(const {
            'speakerAnnouncements': false,
          }).speakerAnnouncements,
          isFalse,
        );
        expect(GestureDto.settingsRequest(speakerAnnouncements: false), {
          'speakerAnnouncements': false,
        });

        final c = container(MockGestureRepository());
        final notifier = c.read(gestureSettingsControllerProvider.notifier);
        final state = await loaded(c);
        expect(state.settings.speakerAnnouncements, isTrue);
        expect(await notifier.setSpeakerAnnouncements(false), isTrue);
        expect(
          c
              .read(gestureSettingsControllerProvider)
              .settings
              .speakerAnnouncements,
          isFalse,
        );
        expect(await notifier.setIdleTimeout(30), isTrue);
        expect(
          c
              .read(gestureSettingsControllerProvider)
              .settings
              .speakerAnnouncements,
          isFalse,
        );
      },
    );

    test(
      'require 2-hand SHAKA: parsed, saved and kept by other changes',
      () async {
        expect(GestureDto.settingsFromJson(const {}).requireActivation, isTrue);
        expect(
          GestureDto.settingsFromJson(const {
            'requireActivation': false,
          }).requireActivation,
          isFalse,
        );
        expect(GestureDto.settingsRequest(requireActivation: false), {
          'requireActivation': false,
        });

        final c = container(MockGestureRepository());
        final notifier = c.read(gestureSettingsControllerProvider.notifier);
        final state = await loaded(c);
        expect(state.settings.requireActivation, isTrue);
        expect(await notifier.setRequireActivation(false), isTrue);
        expect(
          c.read(gestureSettingsControllerProvider).settings.requireActivation,
          isFalse,
        );
        expect(await notifier.setSpeakerAnnouncements(false), isTrue);
        expect(
          c.read(gestureSettingsControllerProvider).settings.requireActivation,
          isFalse,
        );
      },
    );

    test(
      'disabling devices: not default, next one becomes default, its shortcut is dropped',
      () async {
        final c = container(MockGestureRepository());
        final notifier = c.read(gestureSettingsControllerProvider.notifier);
        await loaded(c);
        expect(
          await notifier.assign(
            action: 'SELECT_DEVICE',
            target: 'dev-fan-bed',
            hand: kHandRight,
            gesture: 'ROCK',
          ),
          isTrue,
        );

        expect(
          await notifier.setDeviceGestureEnabled('dev-fan-living', false),
          isTrue,
        );
        var state = c.read(gestureSettingsControllerProvider);
        expect(device(state, 'dev-fan-living').gestureEnabled, isFalse);
        expect(device(state, 'dev-fan-living').defaultDevice, isFalse);
        expect(device(state, 'dev-fan-bed').defaultDevice, isTrue);
        expect(state.shortcuts, isEmpty); // fan-bed is now the default fan
        expect(
          state.defaultGestureFor(device(state, 'dev-fan-living')),
          isNull,
        );

        // Lights: 1 of 2 left -> no "hình chữ L" hint, the last one cannot be switched off
        expect(
          await notifier.setDeviceGestureEnabled('dev-light-bed', false),
          isTrue,
        );
        state = c.read(gestureSettingsControllerProvider);
        expect(
          state.defaultGestureFor(device(state, 'dev-light-ceiling')),
          'Tay trái 1 ngón',
        );
        expect(
          state.disableBlockedReason(device(state, 'dev-light-ceiling')),
          'Phải giữ ít nhất một đèn được điều khiển bằng cử chỉ',
        );
        expect(state.canToggleGesture(device(state, 'dev-ac-bed')), isFalse);
        expect(
          await notifier.setDeviceGestureEnabled('dev-light-ceiling', false),
          isFalse,
        );
        expect(
          await notifier.setDeviceGestureEnabled('dev-light-bed', true),
          isTrue,
        );
        expect(
          device(
            c.read(gestureSettingsControllerProvider),
            'dev-light-bed',
          ).gestureEnabled,
          isTrue,
        );
      },
    );

    test('mock repository validates like the backend', () {
      List<GestureShortcut> v(List<GestureShortcut> s) =>
          MockGestureRepository.validate(s);
      GestureShortcut s(
        String hand,
        String gesture, [
        String action = 'RUN_SCENE',
        String target = 'scene-movie',
      ]) => GestureShortcut(
        hand: hand,
        gesture: gesture,
        action: action,
        target: target,
      );

      expect(
        () => v([s(kHandRight, 'FIST')]),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => v([s(kHandLeft, 'WAVE')]),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => v([s(kHandRight, 'HAND_HEART')]),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => v([s(kHandCombo, 'ROCK+WAVE')]),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => v([s(kHandRight, 'ROCK', 'POWER_ON')]),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => v([s(kHandRight, 'ROCK'), s(kHandLeft, 'FIST')]),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => v([
          s(kHandCombo, 'FIST+ROCK'),
          s(kHandLeft, 'FIST', 'RUN_SCENE', 'scene-sleep'),
        ]),
        throwsA(isA<ValidationException>()),
      );
      expect(
        v([
          s(kHandCombo, 'FIST+ROCK'),
          s(kHandLeft, 'ROCK', 'RUN_SCENE', 'scene-sleep'),
        ]),
        hasLength(2),
      );
    });
  });

  Future<void> pumpHub(WidgetTester tester, {bool canEdit = true}) async {
    await tester.binding.setSurfaceSize(const Size(430, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          gestureRepositoryProvider.overrideWithValue(
            MockGestureRepository(canEdit: canEdit),
          ),
          currentHomeIdProvider.overrideWithValue('home-1'),
        ],
        child: const MaterialApp(home: GestureSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Bottom sheets can be long: scroll inside the sheet until [finder] is visible.
  Future<void> scrollInSheet(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      120,
      scrollable: find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapInSheet(WidgetTester tester, Finder finder) async {
    await scrollInSheet(tester, finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder inSheet(String text) =>
      find.descendant(of: find.byType(BottomSheet), matching: find.text(text));

  testWidgets('hub lists the sections with counts', (tester) async {
    await pumpHub(tester);

    expect(find.text('Cử chỉ điều khiển'), findsOneWidget);
    expect(find.text('Chọn thiết bị cụ thể'), findsOneWidget);
    expect(find.text('Chạy kịch bản'), findsOneWidget);
    expect(find.text('Bật / tắt nhóm thiết bị'), findsOneWidget);
    expect(find.text('Cử chỉ mặc định'), findsOneWidget);
    expect(
      find.text('6 thiết bị có cử chỉ mặc định · 0/4 thiết bị khác đã gán'),
      findsOneWidget,
    );
    expect(find.text('0/2 kịch bản đã gán cử chỉ'), findsOneWidget);
    expect(find.textContaining('5 ngón TV'), findsOneWidget);
    expect(find.textContaining('4 ngón Rèm'), findsOneWidget);
  });

  testWidgets('devices: defaults are locked, other devices get a gesture', (
    tester,
  ) async {
    await pumpHub(tester);
    await tester.tap(find.text('Chọn thiết bị cụ thể'));
    await tester.pumpAndSettle();

    // Default devices show their default gesture
    expect(
      find.text('Tay trái 1 ngón · tay phải hình chữ L để đổi đèn'),
      findsNWidgets(2),
    );
    expect(find.text('Tay trái 3 ngón'), findsWidgets);
    // Non-default devices can be assigned
    expect(find.text('Chưa gán · chạm để gán'), findsNWidgets(4));

    await tester.tap(find.text('Quạt phòng ngủ'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn cử chỉ'), findsOneWidget);
    // Right-hand default gestures are blocked
    expect(inSheet('Mặc định: điều khiển thiết bị'), findsWidgets);

    await tester.tap(inSheet('Tay trái'));
    await tester.pumpAndSettle();
    // Left hand: 1-5 fingers are the default selection gestures, no dynamic gestures
    expect(inSheet('Mặc định: chọn TV'), findsOneWidget);
    expect(inSheet('Vuốt sang trái'), findsNothing);
    await tapInSheet(tester, inSheet('Dấu Rock'));

    expect(find.text('Dấu Rock · tay trái'), findsOneWidget);
    expect(
      find.text('Đã gán "Dấu Rock · tay trái" cho Quạt phòng ngủ'),
      findsOneWidget,
    );

    // Back on the hub, the counter is updated
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      find.text('6 thiết bị có cử chỉ mặc định · 1/4 thiết bị khác đã gán'),
      findsOneWidget,
    );
  });

  testWidgets('scenes: two-hand gesture, then it is taken for the next scene', (
    tester,
  ) async {
    await pumpHub(tester);
    await tester.tap(find.text('Chạy kịch bản'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Xem phim'));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('Hai tay'));
    await tester.pumpAndSettle();
    // Two-hand gestures only (no body pose any more)
    await scrollInSheet(tester, inSheet('Kéo hai tay lại gần'));
    expect(inSheet('Bắt chéo tay hình chữ X'), findsNothing);
    await tapInSheet(tester, inSheet('Tạo hình trái tim'));
    expect(find.text('Tạo hình trái tim · hai tay'), findsOneWidget);

    await tester.tap(find.text('Đi ngủ'));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('Hai tay'));
    await tester.pumpAndSettle();
    await scrollInSheet(tester, inSheet('Đang dùng cho Xem phim'));
    expect(inSheet('Đang dùng cho Xem phim'), findsOneWidget);
    // Choosing a taken gesture does nothing
    await tester.tap(inSheet('Tạo hình trái tim'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tapAt(const Offset(20, 20)); // dismiss
    await tester.pumpAndSettle();

    // Remove the gesture of "Xem phim"
    await tester.tap(find.text('Xem phim'));
    await tester.pumpAndSettle();
    await tapInSheet(tester, inSheet('Xóa cử chỉ đang gán'));
    expect(find.text('Tạo hình trái tim · hai tay'), findsNothing);
    expect(find.text('Đã xóa cử chỉ của Xem phim'), findsOneWidget);
  });

  testWidgets('groups: combo of left + right gesture', (tester) async {
    await pumpHub(tester);
    await tester.tap(find.text('Bật / tắt nhóm thiết bị'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tắt nhóm'));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('Kết hợp'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('combo-left')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nắm tay').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('combo-right')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dấu Rock').last);
    await tester.pumpAndSettle();
    await tapInSheet(tester, inSheet('Dùng cử chỉ kết hợp này'));

    expect(find.text('Nắm tay (trái) + Dấu Rock (phải)'), findsOneWidget);
  });

  testWidgets('defaults screen shows the finger order and light switching', (
    tester,
  ) async {
    await pumpHub(tester);
    await tester.tap(find.text('Cử chỉ mặc định'));
    await tester.pumpAndSettle();

    expect(find.text('TAY TRÁI – CHỌN THIẾT BỊ'), findsOneWidget);
    expect(find.text('5 ngón'), findsOneWidget);
    expect(find.text('TV'), findsOneWidget);
    expect(find.text('Đèn tiếp theo'), findsOneWidget);
    expect(find.text('Hình chữ L / súng'), findsOneWidget);
    expect(find.text('Vuốt sang phải'), findsOneWidget); // AC (tốc độ quạt)
    await tester.scrollUntilVisible(
      find.text('Dấu OK'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Dấu OK'), findsOneWidget);
  });

  testWidgets('settings: idle timeout can be changed', (tester) async {
    await pumpHub(tester);
    expect(find.text('Tự tắt khi không thấy cử chỉ'), findsOneWidget);
    expect(find.text('1 phút'), findsOneWidget);

    await tester.tap(find.text('Tự tắt khi không thấy cử chỉ'));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('30 giây'));
    await tester.pumpAndSettle();

    expect(find.text('30 giây'), findsOneWidget);
    expect(find.text('Tự tắt sau 30 giây không thấy cử chỉ'), findsOneWidget);
  });

  testWidgets('devices: switch off gesture control for one light', (
    tester,
  ) async {
    await pumpHub(tester);
    await tester.tap(find.text('Chọn thiết bị cụ thể'));
    await tester.pumpAndSettle();

    expect(find.text('Tay trái 1 ngón · bật 2/2'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Điều khiển Đèn ngủ bằng cử chỉ'));
    await tester.pumpAndSettle();

    expect(find.text('Không điều khiển bằng cử chỉ'), findsOneWidget);
    expect(find.text('Tay trái 1 ngón · bật 1/2'), findsOneWidget);
    expect(find.text('Đã tắt điều khiển Đèn ngủ bằng cử chỉ'), findsOneWidget);

    // The last light cannot be switched off
    await tester.tap(
      find.bySemanticsLabel('Điều khiển Đèn trần phòng khách bằng cử chỉ'),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Phải giữ ít nhất một đèn được điều khiển bằng cử chỉ'),
      findsOneWidget,
    );
  });

  testWidgets('members see a read-only view', (tester) async {
    await pumpHub(tester, canEdit: false);
    expect(
      find.textContaining('Chỉ chủ nhà mới được gán cử chỉ'),
      findsOneWidget,
    );
    await tester.tap(find.text('Chạy kịch bản'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xem phim'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn cử chỉ'), findsNothing);
    expect(find.text('Chỉ chủ nhà mới được thay đổi cử chỉ.'), findsOneWidget);
  });
}
