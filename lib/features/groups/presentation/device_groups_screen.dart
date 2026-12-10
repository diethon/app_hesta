import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/dashboard_theme.dart';
import '../../../core/widgets/app_pull_to_refresh.dart';
import '../../devices/data/device_providers.dart';
import '../../devices/domain/device.dart';
import '../data/device_group_providers.dart';
import '../domain/device_group.dart';
import '../domain/device_group_capabilities.dart';
import 'widgets/device_group_editor_sheet.dart';

class DeviceGroupsScreen extends ConsumerWidget {
  const DeviceGroupsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupState = ref.watch(deviceGroupsControllerProvider);
    final groups = groupState.groups;
    final allDevices =
        ref.watch(devicesControllerProvider).valueOrNull ?? const <Device>[];

    return DashboardTheme(
      child: Builder(
        builder: (themedContext) {
          final theme = Theme.of(themedContext);
          return DashboardBackground(
            child: Scaffold(
              backgroundColor: Colors.transparent,
              body: AppPullToRefresh(
                onRefresh: () => ref
                    .read(deviceGroupsControllerProvider.notifier)
                    .loadGroups(),
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverAppBar(
                      pinned: true,
                      elevation: 0,
                      toolbarHeight: 64,
                      backgroundColor: theme.colorScheme.surface.withValues(
                        alpha: 0.94,
                      ),
                      surfaceTintColor: Colors.transparent,
                      leading: IconButton(
                        tooltip: MaterialLocalizations.of(
                          themedContext,
                        ).backButtonTooltip,
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: () =>
                            Navigator.of(themedContext).maybePop(),
                      ),
                      titleSpacing: 4,
                      title: Row(
                        children: [
                          const Flexible(
                            child: Text(
                              'Nhóm thiết bị',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 19,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: DashboardPalette.tint,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: DashboardPalette.border,
                              ),
                            ),
                            child: Text(
                              '${groups.length} nhóm',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: DashboardPalette.muted,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ],
                      ),
                      actions: [
                        Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(48, 42),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              backgroundColor: DashboardPalette.activeTint,
                              foregroundColor: DashboardPalette.accent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: const BorderSide(
                                  color: DashboardPalette.activeBorder,
                                ),
                              ),
                            ),
                            onPressed: () =>
                                showDeviceGroupEditorSheet(themedContext),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text(
                              'Tạo nhóm',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (groupState.isLoading && groups.isEmpty)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (groups.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _EmptyGroupsView(
                          errorMessage: groupState.errorMessage,
                          onRetry: () => ref
                              .read(deviceGroupsControllerProvider.notifier)
                              .loadGroups(),
                          onCreate: () =>
                              showDeviceGroupEditorSheet(themedContext),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                        sliver: SliverToBoxAdapter(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final twoColumns = constraints.maxWidth >= 720;
                              final cardWidth = twoColumns
                                  ? (constraints.maxWidth - 14) / 2
                                  : constraints.maxWidth;
                              return Wrap(
                                spacing: 14,
                                runSpacing: 14,
                                children: [
                                  for (final group in groups)
                                    SizedBox(
                                      width: cardWidth,
                                      child: _DeviceGroupCard(
                                        group: group,
                                        allDevices: allDevices,
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _EmptyGroupsView extends StatelessWidget {
  const _EmptyGroupsView({
    required this.onCreate,
    required this.onRetry,
    this.errorMessage,
  });

  final VoidCallback onCreate;
  final VoidCallback onRetry;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: DashboardSurface(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: DashboardPalette.activeTint,
                  border: Border.all(color: DashboardPalette.activeBorder),
                ),
                child: const Icon(
                  Icons.layers_outlined,
                  size: 32,
                  color: DashboardPalette.accent,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                errorMessage != null
                    ? 'Không tải được nhóm thiết bị'
                    : 'Chưa có nhóm thiết bị nào',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: DashboardPalette.ink,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                errorMessage ??
                    'Tạo nhóm (ví dụ: "Đèn phòng khách" hoặc "Điều hòa tầng 1") để điều khiển nhiều thiết bị cùng loại đồng loạt.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: DashboardPalette.muted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              if (errorMessage != null) ...[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Thử lại'),
                ),
                const SizedBox(height: 10),
              ],
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  backgroundColor: DashboardPalette.accent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: onCreate,
                icon: const Icon(Icons.add_rounded),
                label: const Text(
                  'Tạo nhóm đầu tiên',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeviceGroupCard extends ConsumerWidget {
  const _DeviceGroupCard({
    required this.group,
    required this.allDevices,
  });

  final DeviceGroup group;
  final List<Device> allDevices;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final notifier = ref.read(deviceGroupsControllerProvider.notifier);

    final members = resolveGroupMembers(group, allDevices);
    final caps = analyzeGroupCapabilities(members);
    final memberCount = members.isNotEmpty ? members.length : group.deviceCount;
    final categoryInfo = getSelectionDeviceCategory(members);

    final (String, Color, Color, Color)? categoryBadge =
        categoryInfo.hasMixedCategoryConflict
        ? (
            'Hỗn hợp',
            const Color(0xFFFFFBEB),
            const Color(0xFF92400E),
            const Color(0x73D97706),
          )
        : categoryInfo.lockedCategory != null
        ? (
            kGroupCategoryMeta[categoryInfo.lockedCategory]!.shortLabel,
            kGroupCategoryMeta[categoryInfo.lockedCategory]!.bgColor,
            kGroupCategoryMeta[categoryInfo.lockedCategory]!.fgColor,
            kGroupCategoryMeta[categoryInfo.lockedCategory]!.borderColor,
          )
        : null;

    final isBusy = group.isExecuting;

    return DashboardSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: tên nhóm + badges + nút sửa / xóa
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: DashboardPalette.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (categoryBadge != null)
                          _StatusChip(
                            label: categoryBadge.$1,
                            bg: categoryBadge.$2,
                            fg: categoryBadge.$3,
                            border: categoryBadge.$4,
                          ),
                        _StatusChip(
                          label: '$memberCount thiết bị',
                          bg: const Color(0xFFEFF6FF),
                          fg: const Color(0xFF1D4ED8),
                          border: const Color(0x593B82F6),
                        ),
                        _StatusChip(
                          label:
                              '${caps.onlineCount}/$memberCount trực tuyến',
                          bg: caps.onlineCount > 0
                              ? const Color(0xFFECFDF5)
                              : const Color(0xFFF1F5F9),
                          fg: caps.onlineCount > 0
                              ? const Color(0xFF047857)
                              : DashboardPalette.muted,
                          border: caps.onlineCount > 0
                              ? const Color(0x5910B981)
                              : DashboardPalette.border,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Sửa nhóm ${group.name}',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(
                  Icons.edit_outlined,
                  size: 20,
                  color: DashboardPalette.accent,
                ),
                onPressed: () =>
                    showDeviceGroupEditorSheet(context, existingGroup: group),
              ),
              IconButton(
                tooltip: 'Xóa nhóm ${group.name}',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: Color(0xFFBE123C),
                ),
                onPressed: () => _confirmDelete(context, ref),
              ),
            ],
          ),

          // Preview chip các thiết bị thành viên (tối đa 5 + nút +N)
          if (members.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final member in members.take(5))
                  _MemberBadge(device: member),
                if (members.length > 5)
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => showDeviceGroupEditorSheet(
                      context,
                      existingGroup: group,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: DashboardPalette.activeTint,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: DashboardPalette.activeBorder,
                        ),
                      ),
                      child: Text(
                        '+${members.length - 5}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: DashboardPalette.accent,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],

          const SizedBox(height: 12),
          Divider(height: 1, color: DashboardPalette.border),
          const SizedBox(height: 12),

          // Feedback banner khi thực thi lệnh
          if (group.statusMessage != null) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: group.statusIsError
                    ? const Color(0xFFFFF1F2)
                    : isBusy
                    ? DashboardPalette.activeTint
                    : const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: group.statusIsError
                      ? const Color(0x66F43F5E)
                      : isBusy
                      ? DashboardPalette.activeBorder
                      : const Color(0x6610B981),
                ),
              ),
              child: Row(
                children: [
                  if (isBusy) ...[
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: DashboardPalette.accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      group.statusMessage!,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: group.statusIsError
                            ? const Color(0xFFBE123C)
                            : isBusy
                            ? DashboardPalette.accent
                            : const Color(0xFF047857),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // 1. Nút Bật / Tắt tất cả
          if (caps.hasPower) ...[
            Row(
              children: [
                Expanded(
                  child: _ActionPillButton(
                    icon: Icons.power_settings_new_rounded,
                    label: 'Bật tất cả',
                    bg: const Color(0xFFECFDF5),
                    fg: const Color(0xFF047857),
                    border: const Color(0x8C10B981),
                    disabled: isBusy,
                    onTap: () => notifier.toggleGroupPower(group.id, true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ActionPillButton(
                    icon: Icons.power_off_rounded,
                    label: 'Tắt tất cả',
                    bg: const Color(0xFFFFF1F2),
                    fg: const Color(0xFFBE123C),
                    border: const Color(0x80F43F5E),
                    disabled: isBusy,
                    onTap: () => notifier.toggleGroupPower(group.id, false),
                  ),
                ),
              ],
            ),
          ],

          // 2. Điều khiển Rèm & Cửa (OPEN / STOP / CLOSE)
          if (caps.hasAperture) ...[
            if (caps.hasPower) const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _ActionPillButton(
                    label: 'Mở tất cả',
                    bg: const Color(0xFFECFDF5),
                    fg: const Color(0xFF047857),
                    border: const Color(0x8C10B981),
                    disabled: isBusy,
                    onTap: () => notifier.sendGroupAperture(
                      group.id,
                      'OPEN',
                      'Mở tất cả',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ActionPillButton(
                    label: 'Dừng',
                    bg: const Color(0xFFFFFBEB),
                    fg: const Color(0xFF92400E),
                    border: const Color(0x80D97706),
                    disabled: isBusy,
                    onTap: () =>
                        notifier.sendGroupAperture(group.id, 'STOP', 'Dừng'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ActionPillButton(
                    label: 'Đóng tất cả',
                    bg: const Color(0xFFFFF1F2),
                    fg: const Color(0xFFBE123C),
                    border: const Color(0x80F43F5E),
                    disabled: isBusy,
                    onTap: () => notifier.sendGroupAperture(
                      group.id,
                      'CLOSE',
                      'Đóng tất cả',
                    ),
                  ),
                ),
              ],
            ),
          ],

          // 3. Độ sáng chung nhóm (chỉ hiện khi tất cả hỗ trợ chỉnh độ sáng)
          if (caps.hasBrightness) ...[
            const SizedBox(height: 12),
            _BrightnessControlSection(
              brightness: group.currentBrightness.clamp(1, 100),
              disabled: isBusy,
              onChanged: (v) => notifier.setGroupBrightness(group.id, v),
              onCommit: (v) =>
                  notifier.setGroupBrightness(group.id, v, immediate: true),
            ),
          ],

          // 4. Màu sắc chung nhóm (chỉ hiện khi tất cả là LED RGB)
          if (caps.hasColor) ...[
            const SizedBox(height: 12),
            _RgbColorControlSection(
              currentHex: (group.currentColorHex ?? '#f59e0b').toLowerCase(),
              disabled: isBusy,
              onSelectHex: (hex) => notifier.setGroupColor(
                group.id,
                hex,
                group.currentBrightness,
              ),
              onOpenCustomPicker: (hex) => _showCustomColorDialog(
                context,
                initialHex: hex,
                onSelected: (pickedHex) => notifier.setGroupColor(
                  group.id,
                  pickedHex,
                  group.currentBrightness,
                ),
              ),
            ),
          ],

          // 5. Tốc độ quạt chung (chỉ hiện khi tất cả là Quạt)
          if (caps.hasFanSpeed) ...[
            const SizedBox(height: 12),
            _FanSpeedControlSection(
              activeSpeed: group.currentFanSpeed,
              disabled: isBusy,
              onSelectSpeed: (speed) =>
                  notifier.setGroupFanSpeed(group.id, speed),
            ),
          ],

          // 6. Điều hòa chung (chỉ hiện khi tất cả là Điều hòa)
          if (caps.hasAcControl) ...[
            const SizedBox(height: 12),
            _AcGroupControlSection(
              group: group,
              members: members,
              disabled: isBusy,
              onStepTemp: (next) =>
                  notifier.setGroupAcTemperature(group.id, next),
              onSelectMode: (mode, label) =>
                  notifier.setGroupAcMode(group.id, mode, label),
            ),
          ],

          // 7. Cảnh báo nếu nhóm chưa có thiết bị điều khiển được
          if (!caps.hasPower && !caps.hasAperture)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0x66D97706)),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Nhóm chưa có thiết bị điều khiển được.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 40),
                      foregroundColor: const Color(0xFF78350F),
                    ),
                    onPressed: () => showDeviceGroupEditorSheet(
                      context,
                      existingGroup: group,
                    ),
                    child: const Text(
                      'Sửa nhóm',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Xóa nhóm "${group.name}"?'),
        content: const Text(
          'Hành động này chỉ xóa nhóm liên kết, không xóa thiết bị khỏi nhà của bạn.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFBE123C),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              ref
                  .read(deviceGroupsControllerProvider.notifier)
                  .deleteGroup(group.id);
            },
            child: const Text('Xóa nhóm'),
          ),
        ],
      ),
    );
  }

  Future<void> _showCustomColorDialog(
    BuildContext context, {
    required String initialHex,
    required ValueChanged<String> onSelected,
  }) async {
    final initial = parseHexColor(initialHex) ?? const Color(0xFFF59E0B);
    var hsv = HSVColor.fromColor(initial);

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final currentColor = hsv.toColor();
            final hex = colorToHex(currentColor).toUpperCase();
            return AlertDialog(
              title: const Text(
                'Chọn màu RGB tùy chỉnh',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: currentColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: DashboardPalette.border,
                            width: 1.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        hex,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const SizedBox(
                        width: 68,
                        child: Text('Sắc độ', style: TextStyle(fontSize: 12)),
                      ),
                      Expanded(
                        child: Slider(
                          min: 0,
                          max: 360,
                          value: hsv.hue.clamp(0, 360),
                          onChanged: (v) =>
                              setDialogState(() => hsv = hsv.withHue(v)),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const SizedBox(
                        width: 68,
                        child: Text('Độ đậm', style: TextStyle(fontSize: 12)),
                      ),
                      Expanded(
                        child: Slider(
                          min: 0.1,
                          max: 1.0,
                          value: hsv.saturation.clamp(0.1, 1.0),
                          onChanged: (v) => setDialogState(
                            () => hsv = hsv.withSaturation(v),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Hủy'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: DashboardPalette.accent,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    onSelected(colorToHex(hsv.toColor()));
                  },
                  child: const Text('Áp dụng màu'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.bg,
    required this.fg,
    required this.border,
  });

  final String label;
  final Color bg;
  final Color fg;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _MemberBadge extends StatelessWidget {
  const _MemberBadge({required this.device});

  final Device device;

  @override
  Widget build(BuildContext context) {
    final isOnline = device.status == DeviceStatus.online;
    return Container(
      constraints: const BoxConstraints(maxWidth: 150),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: DashboardPalette.tint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: DashboardPalette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isOnline
                  ? const Color(0xFF10B981)
                  : const Color(0xFF94A3B8),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              device.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: DashboardPalette.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionPillButton extends StatelessWidget {
  const _ActionPillButton({
    required this.label,
    required this.bg,
    required this.fg,
    required this.border,
    required this.disabled,
    required this.onTap,
    this.icon,
  });

  final IconData? icon;
  final String label;
  final Color bg;
  final Color fg;
  final Color border;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: disabled ? 0.5 : 1,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: disabled ? null : onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: border),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 17, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrightnessControlSection extends StatelessWidget {
  const _BrightnessControlSection({
    required this.brightness,
    required this.disabled,
    required this.onChanged,
    required this.onCommit,
  });

  final int brightness;
  final bool disabled;
  final ValueChanged<int> onChanged;
  final ValueChanged<int> onCommit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.wb_sunny_rounded,
              size: 16,
              color: Color(0xFFD97706),
            ),
            const SizedBox(width: 6),
            const Expanded(
              child: Text(
                'Độ sáng chung nhóm',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: DashboardPalette.muted,
                ),
              ),
            ),
            Text(
              '$brightness%',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: DashboardPalette.ink,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: const Color(0xFFD97706),
            thumbColor: const Color(0xFFD97706),
            inactiveTrackColor: DashboardPalette.border,
            overlayColor: const Color(0x26D97706),
          ),
          child: Slider(
            min: 1,
            max: 100,
            divisions: 99,
            value: brightness.toDouble().clamp(1, 100),
            onChanged: disabled ? null : (v) => onChanged(v.round()),
            onChangeEnd: disabled ? null : (v) => onCommit(v.round()),
          ),
        ),
        Row(
          children: [
            for (var i = 0; i < kGroupBrightnessPresets.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: _PresetChipButton(
                  label: '${kGroupBrightnessPresets[i]}%',
                  selected: brightness == kGroupBrightnessPresets[i],
                  disabled: disabled,
                  activeBg: const Color(0xFFD97706),
                  activeFg: Colors.white,
                  activeBorder: const Color(0xFFB45309),
                  idleFg: const Color(0xFF78350F),
                  idleBorder: const Color(0x73D97706),
                  onTap: () => onCommit(kGroupBrightnessPresets[i]),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _RgbColorControlSection extends StatelessWidget {
  const _RgbColorControlSection({
    required this.currentHex,
    required this.disabled,
    required this.onSelectHex,
    required this.onOpenCustomPicker,
  });

  final String currentHex;
  final bool disabled;
  final ValueChanged<String> onSelectHex;
  final ValueChanged<String> onOpenCustomPicker;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(top: 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: DashboardPalette.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.palette_outlined,
                size: 16,
                color: Color(0xFFDB2777),
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Màu sắc chung nhóm',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: DashboardPalette.muted,
                  ),
                ),
              ),
              Text(
                currentHex.toUpperCase(),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: DashboardPalette.ink,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final preset in kGroupRgbPresets)
                Semantics(
                  button: true,
                  label: 'Chọn màu ${preset.label}',
                  child: InkWell(
                    onTap: disabled ? null : () => onSelectHex(preset.hex),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      width: 38,
                      height: 38,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: currentHex == preset.hex.toLowerCase()
                              ? DashboardPalette.ink
                              : DashboardPalette.border,
                          width:
                              currentHex == preset.hex.toLowerCase() ? 2 : 1,
                        ),
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: parseHexColor(preset.hex),
                        ),
                      ),
                    ),
                  ),
                ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  side: const BorderSide(color: DashboardPalette.border),
                ),
                onPressed: disabled
                    ? null
                    : () => onOpenCustomPicker(currentHex),
                icon: const Icon(Icons.colorize_rounded, size: 16),
                label: const Text(
                  'Tùy chỉnh',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FanSpeedControlSection extends StatelessWidget {
  const _FanSpeedControlSection({
    required this.activeSpeed,
    required this.disabled,
    required this.onSelectSpeed,
  });

  final int? activeSpeed;
  final bool disabled;
  final ValueChanged<int> onSelectSpeed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(top: 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: DashboardPalette.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.air_rounded,
                size: 16,
                color: DashboardPalette.accent,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Tốc độ quạt chung',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: DashboardPalette.muted,
                  ),
                ),
              ),
              if (activeSpeed != null)
                Text(
                  'Mức $activeSpeed',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: DashboardPalette.ink,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < kGroupFanSpeeds.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _PresetChipButton(
                    label: 'Mức ${kGroupFanSpeeds[i]}',
                    selected: activeSpeed == kGroupFanSpeeds[i],
                    disabled: disabled,
                    activeBg: DashboardPalette.accent,
                    activeFg: Colors.white,
                    activeBorder: DashboardPalette.accentDark,
                    idleFg: DashboardPalette.ink,
                    idleBorder: DashboardPalette.activeBorder,
                    minHeight: 44,
                    onTap: () => onSelectSpeed(kGroupFanSpeeds[i]),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _AcGroupControlSection extends StatelessWidget {
  const _AcGroupControlSection({
    required this.group,
    required this.members,
    required this.disabled,
    required this.onStepTemp,
    required this.onSelectMode,
  });

  final DeviceGroup group;
  final List<Device> members;
  final bool disabled;
  final ValueChanged<int> onStepTemp;
  final void Function(String mode, String label) onSelectMode;

  @override
  Widget build(BuildContext context) {
    final firstAc = members.where(isGroupAcDevice).firstOrNull;
    final rawTemp = firstAc?.temperature ?? 24;
    final tempVal = (group.currentAcTemp ?? rawTemp).clamp(16, 32);
    final modeVal =
        (group.currentAcMode ?? firstAc?.acMode ?? 'COOL').toUpperCase();

    return Container(
      padding: const EdgeInsets.only(top: 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: DashboardPalette.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.thermostat_rounded,
                size: 17,
                color: DashboardPalette.accent,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Điều hòa chung',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: DashboardPalette.muted,
                  ),
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Giảm nhiệt độ nhóm',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                style: IconButton.styleFrom(
                  backgroundColor: DashboardPalette.activeTint,
                  foregroundColor: DashboardPalette.accent,
                ),
                onPressed: (disabled || tempVal <= 16)
                    ? null
                    : () => onStepTemp(tempVal - 1),
                icon: const Icon(Icons.remove_rounded, size: 18),
              ),
              SizedBox(
                width: 54,
                child: Text(
                  '$tempVal°C',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: DashboardPalette.ink,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Tăng nhiệt độ nhóm',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFFFFF7ED),
                  foregroundColor: const Color(0xFFC2410C),
                ),
                onPressed: (disabled || tempVal >= 32)
                    ? null
                    : () => onStepTemp(tempVal + 1),
                icon: const Icon(Icons.add_rounded, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < kGroupAcModes.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: _PresetChipButton(
                    label: kGroupAcModes[i].label,
                    selected: modeVal == kGroupAcModes[i].code,
                    disabled: disabled,
                    activeBg: DashboardPalette.accent,
                    activeFg: Colors.white,
                    activeBorder: DashboardPalette.accentDark,
                    idleFg: DashboardPalette.ink,
                    idleBorder: DashboardPalette.border,
                    minHeight: 42,
                    onTap: () => onSelectMode(
                      kGroupAcModes[i].code,
                      kGroupAcModes[i].label,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _PresetChipButton extends StatelessWidget {
  const _PresetChipButton({
    required this.label,
    required this.selected,
    required this.disabled,
    required this.activeBg,
    required this.activeFg,
    required this.activeBorder,
    required this.idleFg,
    required this.idleBorder,
    required this.onTap,
    this.minHeight = 40,
  });

  final String label;
  final bool selected;
  final bool disabled;
  final Color activeBg;
  final Color activeFg;
  final Color activeBorder;
  final Color idleFg;
  final Color idleBorder;
  final double minHeight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: disabled ? 0.5 : 1,
      child: Material(
        color: selected ? activeBg : Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: disabled ? null : onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: minHeight,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? activeBorder : idleBorder,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected ? activeFg : idleFg,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
