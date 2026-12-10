import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syna/features/groups/data/device_group_providers.dart';
import 'package:syna/features/groups/data/mock_device_group_repository.dart';
import 'package:syna/features/groups/data/models/device_group_dto.dart';
import 'package:syna/features/groups/domain/device_group.dart';
import 'package:syna/features/groups/domain/device_group_repository.dart';
import 'package:syna/features/home/data/home_providers.dart';

class _RecordingGroupRepository implements DeviceGroupRepository {
  _RecordingGroupRepository({this.initialGroups = const []});

  final List<DeviceGroup> initialGroups;
  final List<({String groupId, String action, Map<String, dynamic>? params})>
  commands = [];

  @override
  Future<List<DeviceGroup>> getGroups(String homeId) async => initialGroups;

  @override
  Future<DeviceGroup> createGroup({
    required String homeId,
    required String name,
    required List<String> deviceIds,
    String? icon,
  }) async => DeviceGroup(
    id: 'created-1',
    homeId: homeId,
    name: name,
    deviceIds: deviceIds,
    deviceCount: deviceIds.length,
    icon: icon ?? 'layers',
  );

  @override
  Future<DeviceGroup> updateGroup({
    required String groupId,
    required String name,
    required List<String> deviceIds,
    String? icon,
  }) async => DeviceGroup(
    id: groupId,
    homeId: 'home-1',
    name: name,
    deviceIds: deviceIds,
    deviceCount: deviceIds.length,
    icon: icon ?? 'layers',
  );

  @override
  Future<void> deleteGroup(String groupId) async {}

  @override
  Future<GroupCommandResult> sendGroupCommand({
    required String groupId,
    required String action,
    Map<String, dynamic>? parameters,
  }) async {
    commands.add((groupId: groupId, action: action, params: parameters));
    return GroupCommandResult(
      groupId: groupId,
      action: action,
      totalDevices: 2,
      successCount: 2,
      failureCount: 0,
    );
  }
}

void main() {
  group('Device Groups Domain & DTO Tests (PHO-041)', () {
    test('DeviceGroupDto parses backend response correctly', () {
      final json = {
        'id': 'grp-101',
        'homeId': 'home-uuid-1',
        'name': 'Đèn Phòng Ngủ Master',
        'icon': 'lightbulb',
        'deviceCount': 2,
        'deviceIds': ['dev-1', 'dev-2'],
        'createdAt': '2026-03-22T10:00:00Z',
      };

      final dto = DeviceGroupDto.fromJson(json);
      final domain = dto.toDomain();

      expect(domain.id, 'grp-101');
      expect(domain.name, 'Đèn Phòng Ngủ Master');
      expect(domain.deviceCount, 2);
      expect(domain.deviceIds, contains('dev-1'));
      expect(domain.deviceIds, contains('dev-2'));
      expect(domain.currentBrightness, 100);
    });

    test('GroupCommandResponseDto parses command execution result', () {
      final json = {
        'groupId': 'grp-101',
        'action': 'SET_BRIGHTNESS',
        'totalDevices': 3,
        'successCount': 3,
        'failureCount': 0,
      };

      final dto = GroupCommandResponseDto.fromJson(json);
      final result = dto.toDomain();

      expect(result.groupId, 'grp-101');
      expect(result.action, 'SET_BRIGHTNESS');
      expect(result.totalDevices, 3);
      expect(result.successCount, 3);
      expect(result.isSuccess, isTrue);
    });

    test(
      'MockDeviceGroupRepository performs CRUD and SET_BRIGHTNESS Master Dimmer',
      () async {
        final repo = MockDeviceGroupRepository();

        // 1. Get initial groups
        final initialGroups = await repo.getGroups('home-mock-1');
        expect(initialGroups.length, 2);
        expect(initialGroups.first.name, 'Đèn Phòng Khách & Ban Công');

        // 2. Create new group
        final created = await repo.createGroup(
          homeId: 'home-mock-1',
          name: 'Nhóm Sân Vườn',
          deviceIds: ['dev-garden-1', 'dev-garden-2'],
        );
        expect(created.name, 'Nhóm Sân Vườn');
        expect(created.deviceCount, 2);

        // Verify list increased
        final afterCreate = await repo.getGroups('home-mock-1');
        expect(afterCreate.length, 3);

        // 3. Test Master Dimmer command
        final cmdRes = await repo.sendGroupCommand(
          groupId: initialGroups.first.id,
          action: 'SET_BRIGHTNESS',
          parameters: {'brightness': 45},
        );
        expect(cmdRes.isSuccess, isTrue);

        final updatedGroups = await repo.getGroups('home-mock-1');
        expect(updatedGroups.first.currentBrightness, 45);

        // 4. Update group (UC-GRP-03)
        final updated = await repo.updateGroup(
          groupId: created.id,
          name: 'Nhóm Sân Vườn Mới',
          deviceIds: ['dev-garden-1'],
        );
        expect(updated.name, 'Nhóm Sân Vườn Mới');
        expect(updated.deviceCount, 1);

        // 5. Delete group
        await repo.deleteGroup(created.id);
        final afterDelete = await repo.getGroups('home-mock-1');
        expect(afterDelete.length, 2);
      },
    );

    test(
      'DeviceGroupsController keeps empty result from repository without mock fallback',
      () async {
        final repo = _RecordingGroupRepository(initialGroups: const []);
        final container = ProviderContainer(
          overrides: [
            currentHomeIdProvider.overrideWith((ref) => 'home-real-1'),
            deviceGroupRepositoryProvider.overrideWithValue(repo),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(deviceGroupsControllerProvider.notifier)
            .loadGroups();
        final state = container.read(deviceGroupsControllerProvider);
        expect(state.isLoading, isFalse);
        expect(state.groups, isEmpty);
      },
    );

    test(
      'DeviceGroupsController dispatches aperture, RGB, fan and AC commands cleanly',
      () async {
        final repo = _RecordingGroupRepository(
          initialGroups: const [
            DeviceGroup(
              id: 'grp-1',
              homeId: 'home-1',
              name: 'Nhóm test',
              deviceCount: 2,
              deviceIds: ['d1', 'd2'],
            ),
          ],
        );
        final container = ProviderContainer(
          overrides: [
            currentHomeIdProvider.overrideWith((ref) => 'home-1'),
            deviceGroupRepositoryProvider.overrideWithValue(repo),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(
          deviceGroupsControllerProvider.notifier,
        );
        await notifier.loadGroups();

        await notifier.sendGroupAperture('grp-1', 'OPEN', 'Mở tất cả');
        await notifier.sendGroupAperture('grp-1', 'STOP', 'Dừng');
        await notifier.sendGroupAperture('grp-1', 'CLOSE', 'Đóng tất cả');
        await notifier.setGroupColor('grp-1', '#ff3366', 75);
        await notifier.setGroupFanSpeed('grp-1', 3);
        await notifier.setGroupAcTemperature('grp-1', 21);
        await notifier.setGroupAcMode('grp-1', 'DRY', 'Hút ẩm');

        expect(
          repo.commands.map((c) => c.action).toList(),
          orderedEquals([
            'OPEN',
            'STOP',
            'CLOSE',
            'SET_RGB',
            'SET_SPEED',
            'SET_TEMPERATURE',
            'SET_MODE',
          ]),
        );
        expect(repo.commands[3].params, {
          'r': 255,
          'g': 51,
          'b': 102,
          'brightness': 75,
        });
        expect(repo.commands[4].params, {'speed': 3});
        expect(repo.commands[5].params, {'temperature': 21});
        expect(repo.commands[6].params, {'mode': 'DRY'});

        final g = container.read(deviceGroupsControllerProvider).groups.single;
        expect(g.currentColorHex, '#ff3366');
        expect(g.currentFanSpeed, 3);
        expect(g.currentAcTemp, 21);
        expect(g.currentAcMode, 'DRY');
        expect(g.statusMessage, contains('Chế độ Hút ẩm'));
        expect(g.statusIsError, isFalse);
      },
    );
  });
}
