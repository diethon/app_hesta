import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/glass/glass.dart';
import '../data/gesture_providers.dart';
import '../domain/gesture_models.dart';
import 'gesture_common.dart';
import 'gesture_shortcut_screens.dart';

/// Settings → Cử chỉ điều khiển: activation (2-hand SHAKA on / off, idle timeout), the user shortcuts and the
/// default gestures.
class GestureSettingsScreen extends ConsumerWidget {
  const GestureSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(gestureSettingsControllerProvider);
    final controller = ref.read(gestureSettingsControllerProvider.notifier);

    return GesturePage(
      title: 'Cử chỉ điều khiển',
      subtitle: 'Gesture AI',
      actions: [
        if (state.canEdit && state.shortcuts.isNotEmpty)
          GlassIconButton(
            icon: Icons.restart_alt_rounded,
            tooltip: 'Xóa mọi cử chỉ đã gán',
            onTap: state.isSaving
                ? null
                : () async {
                    final ok = await gestureConfirm(
                      context,
                      title: 'Xóa mọi cử chỉ đã gán?',
                      message:
                          'Các cử chỉ bạn đã gán cho thiết bị, kịch bản và nhóm sẽ bị xóa. '
                          'Cử chỉ mặc định không thay đổi.',
                      confirmLabel: 'Xóa',
                    );
                    if (ok && await controller.resetAll() && context.mounted) {
                      gestureToast(context, 'Đã xóa mọi cử chỉ đã gán');
                    }
                  },
          ),
      ],
      children: (state, catalog) {
        final devices = state.targets.devices;
        final enabledDevices = devices.where((d) => d.gestureEnabled).toList();
        final assignable = enabledDevices.where((d) => !d.defaultDevice).length;
        final disabledCount = devices.length - enabledDevices.length;
        final idle = state.settings.idleTimeoutSeconds;
        final requireActivation = state.settings.requireActivation;
        final groupGestures =
            state.countFor(GestureShortcutAction.groupOn) +
            state.countFor(GestureShortcutAction.groupOff);
        final selectors = [
          for (final t in catalog.deviceTypes)
            if (t.selectGesture != null)
              '${fingerCountLabels[t.selectGesture] ?? t.selectGesture} ${t.nameVi}',
        ].join(', ');
        return [
          GestureInfoCard(
            icon: state.canEdit
                ? Icons.back_hand_rounded
                : Icons.lock_outline_rounded,
            text:
                '${requireActivation ? 'Giơ 2 tay SHAKA để bắt đầu / kết thúc điều khiển. ' : 'Camera điều khiển ngay khi thấy cử chỉ (không cần 2 tay SHAKA). '}'
                'Mặc định: tay trái chọn thiết bị ($selectors), tay phải ra lệnh. '
                'Khi đang chọn Đèn, tay phải làm hình chữ L (ngón cái + ngón trỏ) để chuyển sang đèn tiếp theo. '
                '${state.canEdit ? 'Bạn có thể gán thêm cử chỉ riêng ở các mục dưới đây.' : 'Chỉ chủ nhà mới được gán cử chỉ; bạn đang xem cấu hình hiện tại.'}',
          ),
          const GestureSectionHeader(title: 'Kích hoạt'),
          GestureGroupCard(
            rows: [
              _SwitchRow(
                icon: Icons.back_hand_outlined,
                title: 'Yêu cầu 2 tay SHAKA để bắt đầu',
                subtitle: requireActivation
                    ? 'Chỉ điều khiển sau khi giơ 2 tay SHAKA; giơ lại để kết thúc'
                    : 'Đang tắt · camera điều khiển ngay khi thấy cử chỉ, không tự tắt',
                value: requireActivation,
                onChanged: state.canEdit && !state.isSaving
                    ? (required) async {
                        final ok = await controller.setRequireActivation(
                          required,
                        );
                        if (ok && context.mounted) {
                          gestureToast(
                            context,
                            required
                                ? 'Cần giơ 2 tay SHAKA để bắt đầu điều khiển'
                                : 'Đã tắt yêu cầu 2 tay SHAKA',
                          );
                        }
                      }
                    : null,
                onDisabledTap: state.canEdit
                    ? null
                    : () => gestureToast(
                        context,
                        'Chỉ chủ nhà mới bật / tắt được yêu cầu 2 tay SHAKA',
                      ),
              ),
              if (requireActivation)
                _MenuRow(
                  icon: Icons.timer_outlined,
                  title: 'Tự tắt khi không thấy cử chỉ',
                  subtitle: idle > 0
                      ? 'Sau ${idleTimeoutLabel(idle)} không nhận diện được cử chỉ thì trở về chưa kích hoạt'
                      : 'Không tự tắt · chỉ tắt khi giơ 2 tay SHAKA',
                  value: idleTimeoutLabel(idle),
                  onTap: state.canEdit
                      ? () => _pickIdleTimeout(context, ref, idle)
                      : () => gestureToast(
                          context,
                          'Chỉ chủ nhà mới đổi được thời gian tự tắt',
                        ),
                ),
            ],
          ),
          const GestureSectionHeader(title: 'Loa thông báo'),
          GestureGroupCard(
            rows: [
              _SwitchRow(
                icon: state.settings.speakerAnnouncements
                    ? Icons.volume_up_rounded
                    : Icons.volume_off_rounded,
                title: 'Đọc thông báo cử chỉ qua loa',
                subtitle: state.settings.speakerAnnouncements
                    ? 'Loa đọc khi bật / tắt thiết bị, chọn thiết bị và bật / tắt điều khiển. Không ảnh hưởng trợ lý giọng nói'
                    : 'Đang tắt · cử chỉ vẫn điều khiển bình thường. Trợ lý giọng nói không bị ảnh hưởng',
                value: state.settings.speakerAnnouncements,
                onChanged: state.canEdit && !state.isSaving
                    ? (enabled) async {
                        final ok = await controller.setSpeakerAnnouncements(
                          enabled,
                        );
                        if (ok && context.mounted) {
                          gestureToast(
                            context,
                            enabled
                                ? 'Đã bật loa thông báo cử chỉ'
                                : 'Đã tắt loa thông báo cử chỉ',
                          );
                        }
                      }
                    : null,
                onDisabledTap: state.canEdit
                    ? null
                    : () => gestureToast(
                        context,
                        'Chỉ chủ nhà mới bật / tắt được loa thông báo',
                      ),
              ),
            ],
          ),
          const GestureSectionHeader(title: 'Cử chỉ của bạn'),
          GestureGroupCard(
            rows: [
              _MenuRow(
                icon: Icons.devices_other_rounded,
                title: 'Chọn thiết bị cụ thể',
                subtitle:
                    '${enabledDevices.length - assignable} thiết bị có cử chỉ mặc định · '
                    '${state.countFor(GestureShortcutAction.selectDevice)}/$assignable thiết bị khác đã gán'
                    '${disabledCount > 0 ? ' · $disabledCount thiết bị tắt cử chỉ' : ''}',
                onTap: () =>
                    _open(context, const GestureDeviceShortcutsScreen()),
              ),
              _MenuRow(
                icon: Icons.movie_filter_outlined,
                title: 'Chạy kịch bản',
                subtitle:
                    '${state.countFor(GestureShortcutAction.runScene)}/${state.targets.scenes.length} kịch bản đã gán cử chỉ',
                onTap: () =>
                    _open(context, const GestureSceneShortcutsScreen()),
              ),
              _MenuRow(
                icon: Icons.workspaces_outline,
                title: 'Bật / tắt nhóm thiết bị',
                subtitle:
                    '${state.targets.groups.length} nhóm · $groupGestures cử chỉ',
                onTap: () =>
                    _open(context, const GestureGroupShortcutsScreen()),
              ),
            ],
          ),
          const GestureSectionHeader(title: 'Có sẵn'),
          GestureGroupCard(
            rows: [
              _MenuRow(
                icon: Icons.menu_book_outlined,
                title: 'Cử chỉ mặc định',
                subtitle:
                    'Tay trái 1–5 ngón chọn thiết bị, tay phải ra lệnh (không đổi được)',
                onTap: () => _open(context, const GestureDefaultsScreen()),
              ),
            ],
          ),
        ];
      },
    );
  }

  static void _open(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  static Future<void> _pickIdleTimeout(
    BuildContext context,
    WidgetRef ref,
    int current,
  ) async {
    final choices = [
      ...GestureSettings.idleTimeoutChoices,
      if (!GestureSettings.idleTimeoutChoices.contains(current)) current,
    ];
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Text(
                'Không nhận diện được cử chỉ trong bao lâu thì trở về chưa kích hoạt?',
                style: Theme.of(sheetContext).textTheme.titleSmall,
              ),
            ),
            for (final seconds in choices)
              ListTile(
                title: Text(idleTimeoutLabel(seconds)),
                trailing: seconds == current
                    ? Icon(
                        Icons.check_rounded,
                        color: Theme.of(sheetContext).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(seconds),
              ),
          ],
        ),
      ),
    );
    if (picked == null || picked == current) return;
    final ok = await ref
        .read(gestureSettingsControllerProvider.notifier)
        .setIdleTimeout(picked);
    if (ok && context.mounted) {
      gestureToast(
        context,
        picked > 0
            ? 'Tự tắt sau ${idleTimeoutLabel(picked)} không thấy cử chỉ'
            : 'Đã tắt chế độ tự tắt',
      );
    }
  }
}

/// Row with an on / off switch. [onChanged] null = read-only ([onDisabledTap] explains why).
class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.onDisabledTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final VoidCallback? onDisabledTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onChanged != null ? () => onChanged!(!value) : onDisabledTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 10,
        ),
        child: Row(
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.labelMedium?.copyWith(fontSize: 15),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.value,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// Current value shown before the chevron (e.g. "1 phút").
  final String? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 14,
        ),
        child: Row(
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.labelMedium?.copyWith(fontSize: 15),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: AppSpacing.sm),
              Text(
                value!,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
            Icon(
              Icons.chevron_right_rounded,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
            ),
          ],
        ),
      ),
    );
  }
}
