import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass.dart';
import '../data/gesture_providers.dart';
import '../domain/gesture_models.dart';
import 'gesture_common.dart';
import 'gesture_glyph.dart';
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
/// the other devices can get their own gesture that selects them. For types with 2 or more devices,
/// a switch per device chooses which ones are controlled by gestures at all.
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
        String? header(String type) {
          final ofType = devices.where((d) => d.gestureType == type).toList();
          final select = catalog.selectLabel(type);
          if (ofType.length < 2) return select;
          final on = ofType.where((d) => d.gestureEnabled).length;
          final count = 'bật $on/${ofType.length}';
          return select == null ? count : '$select · $count';
        }

        return [
          GestureInfoCard(
            text:
                'Thiết bị có khóa dùng cử chỉ mặc định. Các thiết bị khác chạm để gán cử chỉ một tay, hai tay '
                'hoặc kết hợp hai tay. Sau khi chọn thiết bị bằng cử chỉ, tay phải điều khiển như bình thường. '
                'Loại nào có từ 2 thiết bị trở lên thì gạt công tắc để chọn thiết bị nào được điều khiển bằng cử chỉ'
                '${state.canEdit ? '' : ' (chỉ chủ nhà mới đổi được)'}.',
          ),
          for (final type in catalog.deviceTypes)
            if (devices.any((d) => d.gestureType == type.code)) ...[
              GestureSectionHeader(
                title: type.nameVi,
                trailing: header(type.code),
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
    final enabled = device.gestureEnabled;
    final chip = !enabled
        ? const GestureChip(
            label: 'Không điều khiển bằng cử chỉ',
            style: GestureChipStyle.empty,
          )
        : defaultGesture != null
        ? GestureChip(label: defaultGesture, style: GestureChipStyle.locked)
        : _chipFor(state, shortcut);
    final VoidCallback onTap = !enabled
        ? () => gestureToast(
            context,
            '${device.name} đang tắt điều khiển bằng cử chỉ'
            '${state.canEdit ? ' · gạt công tắc để bật' : ''}',
          )
        : defaultGesture != null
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
          );
    final subtitle = device.roomName ?? 'Chưa gán phòng';
    if (!state.canToggleGesture(device)) {
      return GestureTargetRow(
        icon: deviceTypeIcon(device.gestureType),
        title: device.name,
        subtitle: subtitle,
        chip: chip,
        onTap: onTap,
      );
    }
    return _ToggleDeviceRow(
      device: device,
      subtitle: subtitle,
      chip: chip,
      onTap: onTap,
      onChanged: state.canEdit && !state.isSaving
          ? (value) => _toggle(context, ref, value)
          : null,
    );
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref, bool enable) async {
    if (!enable) {
      final blocked = state.disableBlockedReason(device);
      if (blocked != null) {
        gestureToast(context, blocked);
        return;
      }
      final shortcut = state.shortcutFor(
        GestureShortcutAction.selectDevice,
        device.id,
      );
      if (shortcut != null) {
        final ok = await gestureConfirm(
          context,
          title: 'Tắt điều khiển ${device.name}?',
          message:
              'Cử chỉ ${state.describe(shortcut)} đang chọn thiết bị này sẽ bị xóa.',
          confirmLabel: 'Tắt',
        );
        if (!ok) return;
      }
    }
    if (!context.mounted) return;
    // The row is rebuilt while saving: keep the messenger, not this row's context.
    final messenger = ScaffoldMessenger.of(context);
    final ok = await ref
        .read(gestureSettingsControllerProvider.notifier)
        .setDeviceGestureEnabled(device.id, enable);
    if (ok) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              enable
                  ? 'Đã bật điều khiển ${device.name} bằng cử chỉ'
                  : 'Đã tắt điều khiển ${device.name} bằng cử chỉ',
            ),
          ),
        );
    }
  }
}

/// A device row with a switch: is the device controlled by gestures?
class _ToggleDeviceRow extends StatelessWidget {
  const _ToggleDeviceRow({
    required this.device,
    required this.subtitle,
    required this.chip,
    required this.onTap,
    required this.onChanged,
  });

  final GestureDeviceTarget device;
  final String subtitle;
  final Widget chip;
  final VoidCallback onTap;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = device.gestureEnabled;
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.35);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 12,
        ),
        child: Row(
          children: [
            Icon(
              deviceTypeIcon(device.gestureType),
              size: 22,
              color: enabled ? theme.colorScheme.primary : muted,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    device.name,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontSize: 15,
                      color: enabled ? null : muted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.55,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  chip,
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Semantics(
              label: 'Điều khiển ${device.name} bằng cử chỉ',
              child: GlassToggle(value: enabled, onChanged: onChanged),
            ),
          ],
        ),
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
                  leading: _GlyphBox(gesture: d.gesture, hand: kHandLeft),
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

  /// One row per action with every gesture that triggers it; each gesture is shown with a hand
  /// drawn in that exact pose (2 fingers = V sign...).
  static List<Widget> _rightHandRows(GestureCatalog catalog, String type) {
    final byAction = <String, List<String>>{};
    final names = <String, String>{};
    for (final d in catalog.defaultsFor(type)) {
      byAction.putIfAbsent(d.action, () => []).add(d.gesture);
      names[d.action] = d.actionNameVi;
    }
    return [
      for (final e in byAction.entries)
        _DefaultActionRow(
          title: e.key == 'DEVICE_NEXT' || e.key == 'DEVICE_PREV'
              ? (e.key == 'DEVICE_NEXT' ? 'Đèn tiếp theo' : 'Đèn trước đó')
              : names[e.key]!,
          gestures: [
            for (final g in e.value) (code: g, name: catalog.gestureName(g)),
          ],
        ),
    ];
  }
}

/// Hình bàn tay trong ô bo góc (cột trái của các dòng cử chỉ mặc định).
class _GlyphBox extends StatelessWidget {
  const _GlyphBox({required this.gesture, this.hand = kHandRight});

  final String gesture;
  final String hand;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: GestureGlyph(gesture: gesture, hand: hand, size: 28),
    );
  }
}

/// Một hành động của tay phải + các cử chỉ kích hoạt nó (mỗi cử chỉ: hình bàn tay + tên).
class _DefaultActionRow extends StatelessWidget {
  const _DefaultActionRow({required this.title, required this.gestures});

  final String title;
  final List<({String code, String name})> gestures;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _GlyphBox(gesture: gestures.first.code),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.labelMedium?.copyWith(fontSize: 15),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final g in gestures)
                      Container(
                        padding: const EdgeInsets.fromLTRB(6, 4, 10, 4),
                        decoration: BoxDecoration(
                          color: onSurface.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureGlyph(gesture: g.code, size: 18),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                g.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: onSurface.withValues(alpha: 0.8),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2, left: AppSpacing.sm),
            child: Icon(
              Icons.lock_outline_rounded,
              size: 14,
              color: onSurface.withValues(alpha: 0.4),
            ),
          ),
        ],
      ),
    );
  }
}
