import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syna/app/theme/app_theme.dart';
import 'package:syna/features/devices/data/device_providers.dart';
import 'package:syna/features/devices/data/mock_device_repository.dart';
import 'package:syna/features/devices/domain/device.dart';
import 'package:syna/features/groups/data/device_group_providers.dart';
import 'package:syna/features/groups/data/mock_device_group_repository.dart';
import 'package:syna/features/groups/domain/device_group.dart';
import 'package:syna/features/groups/domain/device_group_capabilities.dart';
import 'package:syna/features/groups/domain/device_group_repository.dart';
import 'package:syna/features/groups/presentation/device_groups_screen.dart';
import 'package:syna/features/groups/presentation/widgets/device_group_editor_sheet.dart';
import 'package:syna/features/home/data/home_providers.dart';
import 'package:syna/features/rooms/data/room_providers.dart';
import 'package:syna/features/rooms/domain/room.dart';
import 'package:syna/l10n/app_localizations.dart';

class _TestDeviceRepository extends MockDeviceRepository {
  _TestDeviceRepository(this._devices);

  final List<Device> _devices;

  @override
  Future<List<Device>> getDevices() async => _devices;
}

class _TestGroupRepository implements DeviceGroupRepository {
  _TestGroupRepository(this._groups);

  final List<DeviceGroup> _groups;

  @override
  Future<List<DeviceGroup>> getGroups(String homeId) async => _groups;

  @override
  Future<DeviceGroup> createGroup({
    required String homeId,
    required String name,
    required List<String> deviceIds,
    String? icon,
  }) async => DeviceGroup(
    id: 'new',
    homeId: homeId,
    name: name,
    deviceIds: deviceIds,
    deviceCount: deviceIds.length,
  );

  @override
  Future<DeviceGroup> updateGroup({
    required String groupId,
    required String name,
    required List<String> deviceIds,
    String? icon,
  }) async => DeviceGroup(
    id: groupId,
    homeId: 'h',
    name: name,
    deviceIds: deviceIds,
    deviceCount: deviceIds.length,
  );

  @override
  Future<void> deleteGroup(String groupId) async {}

  @override
  Future<GroupCommandResult> sendGroupCommand({
    required String groupId,
    required String action,
    Map<String, dynamic>? parameters,
  }) async => GroupCommandResult(
    groupId: groupId,
    action: action,
    totalDevices: 1,
    successCount: 1,
    failureCount: 0,
  );
}

Device _dev(
  String id,
  String rawType, {
  DeviceType type = DeviceType.light,
  String? access,
  bool online = true,
  Map<String, List<String>>? caps,
}) => Device(
  id: id,
  name: id,
  roomId: 'r',
  type: type,
  status: online ? DeviceStatus.online : DeviceStatus.offline,
  isOn: false,
  rawType: rawType,
  accessLevel: access,
  capabilities: caps,
);

void main() {
  group('Group category classification (web parity)', () {
    test('maps each raw type to the same category as the web', () {
      expect(
        getGroupDeviceCategory(_dev('a', 'LIGHT')),
        GroupDeviceCategory.light,
      );
      expect(
        getGroupDeviceCategory(_dev('b', 'LED_RGB')),
        GroupDeviceCategory.ledRgb,
      );
      expect(
        getGroupDeviceCategory(_dev('c', 'AIR_CONDITIONER')),
        GroupDeviceCategory.airConditioner,
      );
      expect(getGroupDeviceCategory(_dev('d', 'FAN')), GroupDeviceCategory.fan);
      expect(getGroupDeviceCategory(_dev('e', 'TV')), GroupDeviceCategory.tv);
      expect(
        getGroupDeviceCategory(_dev('f', 'WATER_PUMP')),
        GroupDeviceCategory.waterPump,
      );
      expect(
        getGroupDeviceCategory(_dev('g', 'CURTAIN')),
        GroupDeviceCategory.aperture,
      );
      expect(
        getGroupDeviceCategory(_dev('h', 'SMART_PLUG')),
        GroupDeviceCategory.switchPlug,
      );
    });

    test('sensors, cameras and view-only devices are not controllable', () {
      expect(
        getGroupDeviceCategory(_dev('s', 'MOTION_SENSOR')),
        GroupDeviceCategory.none,
      );
      expect(
        getGroupDeviceCategory(_dev('c', 'CAMERA_AI')),
        GroupDeviceCategory.none,
      );
      expect(
        getGroupDeviceCategory(_dev('v', 'LIGHT', access: 'VIEW')),
        GroupDeviceCategory.none,
      );
    });

    test('mixed selection is flagged and blocks other categories', () {
      final light = _dev('l', 'LIGHT');
      final fan = _dev('f', 'FAN');
      final mixed = getSelectionDeviceCategory([light, fan]);
      expect(mixed.hasMixedCategoryConflict, isTrue);

      final single = getSelectionDeviceCategory([light]);
      expect(single.lockedCategory, GroupDeviceCategory.light);
      expect(isDeviceCompatibleWithSelection(fan, [light]), isFalse);
      expect(
        isDeviceCompatibleWithSelection(_dev('l2', 'LIGHT'), [light]),
        isTrue,
      );
    });
  });

  group('Group capability matrix', () {
    test('TV group only gets power, never brightness', () {
      final caps = analyzeGroupCapabilities([
        _dev('t1', 'TV'),
        _dev('t2', 'TV', online: false),
      ]);
      expect(caps.hasPower, isTrue);
      expect(caps.hasBrightness, isFalse);
      expect(caps.hasColor, isFalse);
      expect(caps.onlineCount, 1);
    });

    test('RGB group gets power, brightness and colour', () {
      final caps = analyzeGroupCapabilities([
        _dev('r1', 'LED_RGB'),
        _dev('r2', 'LED_RGB'),
      ]);
      expect(caps.hasBrightness, isTrue);
      expect(caps.hasColor, isTrue);
    });

    test('AC, fan and aperture groups expose their own controls', () {
      expect(
        analyzeGroupCapabilities([_dev('a', 'AIR_CONDITIONER')]).hasAcControl,
        isTrue,
      );
      expect(analyzeGroupCapabilities([_dev('f', 'FAN')]).hasFanSpeed, isTrue);
      final door = analyzeGroupCapabilities([_dev('d', 'ROLLING_DOOR')]);
      expect(door.hasAperture, isTrue);
      expect(door.hasPower, isFalse);
    });

    test('explicit capabilities without brightness disable dimming', () {
      final caps = analyzeGroupCapabilities([
        _dev(
          'l',
          'LIGHT',
          caps: {
            'POWER': ['TURN_ON', 'TURN_OFF'],
          },
        ),
      ]);
      expect(caps.hasBrightness, isFalse);
    });
  });

  test('resolveGroupMembers prefers live device state', () {
    final live = _dev('x', 'LIGHT', online: true);
    final stale = _dev('x', 'LIGHT', online: false);
    final group = DeviceGroup(
      id: 'g',
      homeId: 'h',
      name: 'G',
      devices: [stale],
    );
    expect(
      resolveGroupMembers(group, [live]).single.status,
      DeviceStatus.online,
    );
  });

  test('clearStatusMessage resets the feedback banner', () {
    const g = DeviceGroup(
      id: 'g',
      homeId: 'h',
      name: 'G',
      statusMessage: 'x',
      statusIsError: true,
    );
    final cleared = g.copyWith(clearStatusMessage: true);
    expect(cleared.statusMessage, isNull);
    expect(cleared.statusIsError, isFalse);
  });

  test('mock repository keeps fan / AC / RGB state', () async {
    final repo = MockDeviceGroupRepository();
    final id = (await repo.getGroups('home-mock-1')).first.id;
    await repo.sendGroupCommand(
      groupId: id,
      action: 'SET_SPEED',
      parameters: {'speed': 2},
    );
    await repo.sendGroupCommand(
      groupId: id,
      action: 'SET_TEMPERATURE',
      parameters: {'temperature': 40},
    );
    await repo.sendGroupCommand(
      groupId: id,
      action: 'SET_MODE',
      parameters: {'mode': 'dry'},
    );
    await repo.sendGroupCommand(
      groupId: id,
      action: 'SET_RGB',
      parameters: {'r': 255, 'g': 0, 'b': 0},
    );
    final g = (await repo.getGroups('home-mock-1')).first;
    expect(g.currentFanSpeed, 2);
    expect(g.currentAcTemp, 32);
    expect(g.currentAcMode, 'DRY');
    expect(g.currentColorHex, '#ff0000');
  });

  test('normalizeGroupSearchText strips Vietnamese accents', () {
    expect(
      normalizeGroupSearchText('Điều Hòa Phòng Khách'),
      'dieu hoa phong khach',
    );
  });

  group('DeviceGroupsScreen & Editor Sheet widget tests (360dp)', () {
    testWidgets(
      'DeviceGroupsScreen renders capability-specific controls without overflow',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 1400));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final devices = [
          _dev('tv-1', 'TV', type: DeviceType.tv),
          _dev('rgb-1', 'LED_RGB', type: DeviceType.ledRgb),
          _dev('ac-1', 'AIR_CONDITIONER', type: DeviceType.thermostat),
          _dev('fan-1', 'FAN', type: DeviceType.fan),
          _dev('door-1', 'CURTAIN', type: DeviceType.lock),
        ];
        final groups = [
          DeviceGroup(
            id: 'g-tv',
            homeId: 'h',
            name: 'Nhóm TV',
            deviceCount: 1,
            deviceIds: const ['tv-1'],
            devices: [devices[0]],
          ),
          DeviceGroup(
            id: 'g-rgb',
            homeId: 'h',
            name: 'Nhóm LED RGB',
            deviceCount: 1,
            deviceIds: const ['rgb-1'],
            devices: [devices[1]],
          ),
          DeviceGroup(
            id: 'g-ac',
            homeId: 'h',
            name: 'Nhóm Điều Hòa',
            deviceCount: 1,
            deviceIds: const ['ac-1'],
            devices: [devices[2]],
          ),
          DeviceGroup(
            id: 'g-fan',
            homeId: 'h',
            name: 'Nhóm Quạt',
            deviceCount: 1,
            deviceIds: const ['fan-1'],
            devices: [devices[3]],
          ),
          DeviceGroup(
            id: 'g-door',
            homeId: 'h',
            name: 'Nhóm Rèm Cửa',
            deviceCount: 1,
            deviceIds: const ['door-1'],
            devices: [devices[4]],
          ),
        ];

        final deviceRepo = _TestDeviceRepository(devices);
        final groupRepo = _TestGroupRepository(groups);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentHomeIdProvider.overrideWith((ref) => 'h'),
              deviceRepositoryProvider.overrideWithValue(deviceRepo),
              devicesControllerProvider.overrideWith(
                (ref) => DevicesController(deviceRepo)..load(),
              ),
              deviceGroupRepositoryProvider.overrideWithValue(groupRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('vi'),
              home: const DeviceGroupsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Nhóm TV'), findsOneWidget);
        expect(find.text('Nhóm LED RGB'), findsOneWidget);
        expect(find.text('Nhóm Điều Hòa'), findsOneWidget);
        expect(find.text('Nhóm Quạt'), findsOneWidget);
        expect(find.text('Nhóm Rèm Cửa'), findsOneWidget);

        // Chỉ nhóm LED RGB mới hiện Độ sáng chung nhóm và Màu sắc chung nhóm
        expect(find.text('Độ sáng chung nhóm'), findsOneWidget);
        expect(find.text('Màu sắc chung nhóm'), findsOneWidget);
        expect(find.text('Điều hòa chung'), findsOneWidget);
        expect(find.text('Hút ẩm'), findsOneWidget);
        expect(find.text('Tốc độ quạt chung'), findsOneWidget);
        expect(find.text('Mở tất cả'), findsOneWidget);
        expect(find.text('Dừng'), findsOneWidget);
        expect(find.text('Đóng tất cả'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'DeviceGroupEditorSheet filters by category, auto-locks selection, and previews caps',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final devices = [
          _dev(
            'l1',
            'LIGHT',
            type: DeviceType.light,
          ).copyWith(name: 'Đèn Trần'),
          _dev('f1', 'FAN', type: DeviceType.fan).copyWith(name: 'Quạt Trần'),
          _dev(
            's1',
            'MOTION_SENSOR',
            type: DeviceType.sensor,
          ).copyWith(name: 'Cảm Biến'),
        ];
        final deviceRepo = _TestDeviceRepository(devices);
        final groupRepo = _TestGroupRepository(const []);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentHomeIdProvider.overrideWith((ref) => 'h'),
              deviceRepositoryProvider.overrideWithValue(deviceRepo),
              devicesControllerProvider.overrideWith(
                (ref) => DevicesController(deviceRepo)..load(),
              ),
              deviceGroupRepositoryProvider.overrideWithValue(groupRepo),
              roomsProvider.overrideWith(
                (ref) => const [
                  Room(
                    id: 'r',
                    name: 'Phòng khách',
                    deviceCount: 3,
                    activeCount: 1,
                    temperature: 26,
                  ),
                ],
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('vi'),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => Center(
                    child: ElevatedButton(
                      onPressed: () => showDeviceGroupEditorSheet(ctx),
                      child: const Text('Mở trình tạo nhóm'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Mở trình tạo nhóm'));
        await tester.pumpAndSettle();

        // Cảm biến bị ẩn khỏi danh sách chọn
        expect(find.text('Đèn Trần'), findsOneWidget);
        expect(find.text('Quạt Trần'), findsOneWidget);
        expect(find.text('Cảm Biến'), findsNothing);

        // Chọn Đèn Trần -> tự khóa sang category Đèn & hiện preview Bật/Tắt + Độ sáng chung
        final lightFinder = find.text('Đèn Trần');
        await tester.ensureVisible(lightFinder);
        await tester.tap(lightFinder);
        await tester.pumpAndSettle();

        expect(find.text('Điều khiển nhóm sẽ có:'), findsOneWidget);
        expect(find.text('Bật/Tắt (1)'), findsOneWidget);
        expect(find.text('Độ sáng chung'), findsOneWidget);

        // Chuyển bộ lọc category sang Quạt -> bỏ chọn Đèn Trần, hiện Quạt Trần
        final fanCatFinder = find.text('Quạt (1)');
        await tester.ensureVisible(fanCatFinder);
        await tester.tap(fanCatFinder);
        await tester.pumpAndSettle();
        expect(find.text('Quạt Trần'), findsOneWidget);
        expect(find.text('Đèn Trần'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
