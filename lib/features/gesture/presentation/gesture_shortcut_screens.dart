import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/gesture_providers.dart';
import '../domain/gesture_models.dart';
import 'gesture_common.dart';
import 'gesture_picker.dart';

Widget _chipFor(GestureSettingsState state, GestureShortcut? shortcut) =>
    shortcut == null
    ? GestureChip(
        label: state.canEdit ? 'Chưa gán · chạm để gán' : 'Chưa gán',
        style: GestureChipStyle.empty,
      )
    : GestureChip(
        label: state.describe(shortcut),
        style: GestureChipStyle.assigned,
      );

/// Devices grouped by type. Devices reachable with the default gestures show them (read-only);
/// the other devices can get their own gesture that selects them.
class GestureDeviceShortcutsScreen extends ConsumerWidget {
  const GestureDeviceShortcutsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GesturePage(
      title: 'Chọn thiết bị cụ thể',
      subtitle: 'Cử chỉ chọn thiết bị',
      children: (state, catalog) {
        final devices = state.targets.devices;
        if (devices.isEmpty) {
          return const [
            GestureInfoCard(
              text:
                  'Nhà chưa có thiết bị nào điều khiển được bằng cử chỉ (đèn, điều hòa, quạt, máy bơm, rèm).',
            ),
          ];
        }
        return [
          const GestureInfoCard(
            text:
                'Thiết bị có khóa dùng cử chỉ mặc định. Các thiết bị khác chạm để gán cử chỉ một tay, hai tay '
                'hoặc kết hợp hai tay. Sau khi chọn thiết bị bằng cử chỉ, tay phải điều khiển như bình thường.',
          ),
          for (final type in catalog.deviceTypes)
            if (devices.any((d) => d.gestureType == type.code)) ...[
              GestureSectionHeader(
                title: type.nameVi,
                trailing: catalog.selectLabel(type.code),
              ),
              GestureGroupCard(
                rows: [
                  for (final d in devices.where(
                    (d) => d.gestureType == type.code,
                  ))
                    _DeviceRow(device: d, state: state),
                ],
              ),
            ],
        ];
      },
    );
  }
}

class _DeviceRow extends ConsumerWidget {
  const _DeviceRow({required this.device, required this.state});

  final GestureDeviceTarget device;
  final GestureSettingsState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final defaultGesture = state.defaultGestureFor(device);
    final shortcut = state.shortcutFor(
      GestureShortcutAction.selectDevice,
      device.id,
    );
    return GestureTargetRow(
      icon: deviceTypeIcon(device.gestureType),
      title: device.name,
      subtitle: device.roomName ?? 'Chưa gán phòng',
      chip: defaultGesture != null
          ? GestureChip(label: defaultGesture, style: GestureChipStyle.locked)
          : _chipFor(state, shortcut),
      onTap: defaultGesture != null
          ? () => gestureToast(
              context,
              '${device.name} dùng cử chỉ mặc định: $defaultGesture',
            )
          : () => editShortcut(
              context,
              ref,
              action: GestureShortcutAction.selectDevice,
              target: device.id,
              targetName: device.name,
            ),
    );
  }
}

class GestureSceneShortcutsScreen extends ConsumerWidget {
  const GestureSceneShortcutsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GesturePage(
      title: 'Chạy kịch bản',
      subtitle: 'Cử chỉ chạy kịch bản',
      children: (state, catalog) {
        final scenes = state.targets.scenes;
        if (scenes.isEmpty) {
          return const [
            GestureInfoCard(
              text: 'Nhà chưa có kịch bản nào. Hãy tạo kịch bản trước.',
            ),
          ];
        }
        return [
          const GestureInfoCard(
            text:
                'Chạm vào kịch bản để gán cử chỉ. Làm cử chỉ đó trước camera là kịch bản chạy ngay, '
                'không cần chọn thiết bị.',
          ),
          const GestureSectionHeader(title: 'Kịch bản'),
          GestureGroupCard(
            rows: [
              for (final scene in scenes)
                GestureTargetRow(
                  icon: Icons.movie_filter_outlined,
                  title: scene.name,
                  chip: _chipFor(
                    state,
                    state.shortcutFor(GestureShortcutAction.runScene, scene.id),
                  ),
                  onTap: () => editShortcut(
                    context,
                    ref,
                    action: GestureShortcutAction.runScene,
                    target: scene.id,
                    targetName: scene.name,
                  ),
                ),
            ],
          ),
        ];
      },
    );
  }
}

class GestureGroupShortcutsScreen extends ConsumerWidget {
  const GestureGroupShortcutsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GesturePage(
      title: 'Nhóm thiết bị',
      subtitle: 'Cử chỉ bật / tắt nhóm',
      children: (state, catalog) {
        final groups = state.targets.groups;
        if (groups.isEmpty) {
          return const [
            GestureInfoCard(
              text: 'Nhà chưa có nhóm thiết bị nào. Hãy tạo nhóm trước.',
            ),
          ];
        }
        return [
          const GestureInfoCard(
            text: 'Mỗi nhóm có thể có một cử chỉ bật và một cử chỉ tắt.',
          ),
          for (final group in groups) ...[
            GestureSectionHeader(title: group.name),
            GestureGroupCard(
              rows: [
                for (final (action, label, icon) in const [
                  (
                    GestureShortcutAction.groupOn,
                    'Bật nhóm',
                    Icons.power_settings_new_rounded,
                  ),
                  (
                    GestureShortcutAction.groupOff,
                    'Tắt nhóm',
                    Icons.power_off_outlined,
                  ),
                ])
                  GestureTargetRow(
                    icon: icon,
                    title: label,
                    chip: _chipFor(state, state.shortcutFor(action, group.id)),
                    onTap: () => editShortcut(
                      context,
                      ref,
                      action: action,
                      target: group.id,
                      targetName: '$label ${group.name}',
                    ),
                  ),
              ],
            ),
          ],
        ];
      },
    );
  }
}

/// Read-only view of the fixed default gestures.
class GestureDefaultsScreen extends ConsumerWidget {
  const GestureDefaultsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GesturePage(
      title: 'Cử chỉ mặc định',
      subtitle: 'Không đổi được',
      children: (state, catalog) {
        final left = catalog
            .defaultsFor('GLOBAL')
            .where((d) => d.hand == kHandLeft)
            .toList();
        final reserved = catalog.gestures.where((g) => g.reserved).toList();
        return [
          const GestureSectionHeader(title: 'Tay trái – chọn thiết bị'),
          GestureGroupCard(
            rows: [
              for (final d in left)
                GestureTargetRow(
                  icon: deviceTypeIcon(d.target ?? ''),
                  title: catalog.deviceTypeName(d.target ?? ''),
                  subtitle: catalog.gestureName(d.gesture),
                  chip: GestureChip(
                    label:
                        fingerCountLabels[d.gesture] ??
                        catalog.gestureName(d.gesture),
                    style: GestureChipStyle.locked,
                  ),
                ),
            ],
          ),
          for (final type in catalog.deviceTypes) ...[
            GestureSectionHeader(
              title: 'Tay phải – ${type.nameVi}',
              trailing: catalog.selectLabel(type.code),
            ),
            GestureGroupCard(rows: _rightHandRows(catalog, type.code)),
          ],
          const GestureSectionHeader(title: 'Cử chỉ hệ thống'),
          GestureGroupCard(
            rows: [
              for (final g in reserved)
                GestureTargetRow(
                  icon: Icons.shield_outlined,
                  title: g.nameVi,
                  subtitle: g.reservedReason,
                  chip: const GestureChip(
                    label: 'Hệ thống',
                    style: GestureChipStyle.locked,
                  ),
                ),
            ],
          ),
        ];
      },
    );
  }

  /// One row per action with every gesture that triggers it.
  static List<Widget> _rightHandRows(GestureCatalog catalog, String type) {
    final byAction = <String, List<String>>{};
    final names = <String, String>{};
    for (final d in catalog.defaultsFor(type)) {
      byAction
          .putIfAbsent(d.action, () => [])
          .add(catalog.gestureName(d.gesture));
      names[d.action] = d.actionNameVi;
    }
    return [
      for (final e in byAction.entries)
        GestureTargetRow(
          icon: Icons.front_hand_outlined,
          title: e.key == 'DEVICE_NEXT' || e.key == 'DEVICE_PREV'
              ? (e.key == 'DEVICE_NEXT' ? 'Đèn tiếp theo' : 'Đèn trước đó')
              : names[e.key]!,
          chip: GestureChip(
            label: e.value.join(' / '),
            style: GestureChipStyle.locked,
          ),
        ),
    ];
  }
}
