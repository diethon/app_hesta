import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/dashboard_theme.dart';
import '../../devices/data/device_providers.dart';
import '../../devices/domain/device.dart';
import '../data/device_group_providers.dart';
import '../domain/device_group.dart';
import '../domain/device_group_capabilities.dart';
import 'widgets/device_group_editor_sheet.dart';

class DeviceGroupStrip extends ConsumerWidget {
  const DeviceGroupStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final groupState = ref.watch(deviceGroupsControllerProvider);
    final groups = groupState.groups;
    final allDevices =
        ref.watch(devicesControllerProvider).valueOrNull ?? const <Device>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      'Nhóm thiết bị',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: DashboardPalette.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: DashboardPalette.tint,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: DashboardPalette.border),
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      foregroundColor: DashboardPalette.accent,
                    ),
                    onPressed: () => showDeviceGroupEditorSheet(context),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text(
                      'Tạo nhóm',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (groups.isNotEmpty)
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        foregroundColor: DashboardPalette.accent,
                      ),
                      onPressed: () => context.push('/groups'),
                      child: const Text(
                        'Xem tất cả',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (groups.isEmpty)
          DashboardSurface(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: DashboardPalette.activeTint,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: DashboardPalette.activeBorder),
                  ),
                  child: const Icon(
                    Icons.layers_outlined,
                    size: 20,
                    color: DashboardPalette.accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Chưa có nhóm thiết bị',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: DashboardPalette.ink,
                    ),
                  ),
                ),
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 42),
                    backgroundColor: DashboardPalette.activeTint,
                    foregroundColor: DashboardPalette.accent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: const BorderSide(
                        color: DashboardPalette.activeBorder,
                      ),
                    ),
                  ),
                  onPressed: () => showDeviceGroupEditorSheet(context),
                  child: const Text(
                    'Tạo nhóm',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          )
        else
          SizedBox(
            height: 206,
            child: ListView.separated(
              padding: EdgeInsets.zero,
              clipBehavior: Clip.none,
              scrollDirection: Axis.horizontal,
              itemCount: groups.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                return _CompactGroupCard(
                  group: groups[index],
                  allDevices: allDevices,
                );
              },
            ),
          ),
        const SizedBox(height: 16),
      ],
    );
  }
}

class _CompactGroupCard extends ConsumerWidget {
  const _CompactGroupCard({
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
    final categoryLabel = categoryInfo.hasMixedCategoryConflict
        ? 'Hỗn hợp'
        : categoryInfo.lockedCategory != null
        ? kGroupCategoryMeta[categoryInfo.lockedCategory]!.shortLabel
        : '$memberCount thiết bị';

    return SizedBox(
      width: 288,
      child: DashboardSurface(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => context.push('/groups'),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          group.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: DashboardPalette.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: DashboardPalette.activeTint,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: DashboardPalette.activeBorder,
                                ),
                              ),
                              child: Text(
                                categoryLabel,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: DashboardPalette.accent,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '${caps.onlineCount}/$memberCount trực tuyến',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: DashboardPalette.muted,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: DashboardPalette.muted,
                  ),
                ],
              ),
            ),

            // 1 dòng điều khiển capability nhanh theo đúng loại thiết bị
            _CompactCapabilityLine(
              group: group,
              members: members,
              caps: caps,
              notifier: notifier,
            ),

            // Nút nguồn / cửa-rèm chính
            if (caps.hasAperture)
              Row(
                children: [
                  Expanded(
                    child: _CompactActionBtn(
                      label: 'Mở',
                      bg: const Color(0xFFECFDF5),
                      fg: const Color(0xFF047857),
                      border: const Color(0x8C10B981),
                      onTap: group.isExecuting
                          ? null
                          : () => notifier.sendGroupAperture(
                              group.id,
                              'OPEN',
                              'Mở tất cả',
                            ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _CompactActionBtn(
                      label: 'Dừng',
                      bg: const Color(0xFFFFFBEB),
                      fg: const Color(0xFF92400E),
                      border: const Color(0x80D97706),
                      onTap: group.isExecuting
                          ? null
                          : () => notifier.sendGroupAperture(
                              group.id,
                              'STOP',
                              'Dừng',
                            ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _CompactActionBtn(
                      label: 'Đóng',
                      bg: const Color(0xFFFFF1F2),
                      fg: const Color(0xFFBE123C),
                      border: const Color(0x80F43F5E),
                      onTap: group.isExecuting
                          ? null
                          : () => notifier.sendGroupAperture(
                              group.id,
                              'CLOSE',
                              'Đóng tất cả',
                            ),
                    ),
                  ),
                ],
              )
            else if (caps.hasPower)
              Row(
                children: [
                  Expanded(
                    child: _CompactActionBtn(
                      label: 'Bật hết',
                      bg: const Color(0xFFECFDF5),
                      fg: const Color(0xFF047857),
                      border: const Color(0x8C10B981),
                      onTap: group.isExecuting
                          ? null
                          : () => notifier.toggleGroupPower(group.id, true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _CompactActionBtn(
                      label: 'Tắt hết',
                      bg: const Color(0xFFFFF1F2),
                      fg: const Color(0xFFBE123C),
                      border: const Color(0x80F43F5E),
                      onTap: group.isExecuting
                          ? null
                          : () => notifier.toggleGroupPower(group.id, false),
                    ),
                  ),
                ],
              )
            else
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () =>
                    showDeviceGroupEditorSheet(context, existingGroup: group),
                child: Container(
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0x66D97706)),
                  ),
                  child: const Text(
                    'Chỉnh sửa nhóm',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CompactCapabilityLine extends StatelessWidget {
  const _CompactCapabilityLine({
    required this.group,
    required this.members,
    required this.caps,
    required this.notifier,
  });

  final DeviceGroup group;
  final List<Device> members;
  final GroupCapabilitySummary caps;
  final DeviceGroupsController notifier;

  @override
  Widget build(BuildContext context) {
    if (caps.hasAcControl) {
      final firstAc = members.where(isGroupAcDevice).firstOrNull;
      final tempVal =
          (group.currentAcTemp ?? firstAc?.temperature ?? 24).clamp(16, 32);
      final modeCode =
          (group.currentAcMode ?? firstAc?.acMode ?? 'COOL').toUpperCase();
      final modeLabel =
          kGroupAcModes
              .where((m) => m.code == modeCode)
              .firstOrNull
              ?.label ??
          modeCode;
      return Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: DashboardPalette.tint,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: DashboardPalette.border),
            ),
            child: Text(
              modeLabel,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: DashboardPalette.accent,
              ),
            ),
          ),
          const Spacer(),
          IconButton(
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            padding: EdgeInsets.zero,
            onPressed: (group.isExecuting || tempVal <= 16)
                ? null
                : () => notifier.setGroupAcTemperature(group.id, tempVal - 1),
            icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
          ),
          Text(
            '$tempVal°C',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: DashboardPalette.ink,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          IconButton(
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            padding: EdgeInsets.zero,
            onPressed: (group.isExecuting || tempVal >= 32)
                ? null
                : () => notifier.setGroupAcTemperature(group.id, tempVal + 1),
            icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
          ),
        ],
      );
    }

    if (caps.hasFanSpeed) {
      return Row(
        children: [
          for (var i = 0; i < kGroupFanSpeeds.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: group.isExecuting
                    ? null
                    : () => notifier.setGroupFanSpeed(
                        group.id,
                        kGroupFanSpeeds[i],
                      ),
                child: Container(
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: group.currentFanSpeed == kGroupFanSpeeds[i]
                        ? DashboardPalette.accent
                        : DashboardPalette.tint,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: group.currentFanSpeed == kGroupFanSpeeds[i]
                          ? DashboardPalette.accentDark
                          : DashboardPalette.border,
                    ),
                  ),
                  child: Text(
                    'Mức ${kGroupFanSpeeds[i]}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: group.currentFanSpeed == kGroupFanSpeeds[i]
                          ? Colors.white
                          : DashboardPalette.ink,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    }

    if (caps.hasBrightness) {
      return Row(
        children: [
          const Icon(
            Icons.wb_sunny_rounded,
            size: 16,
            color: Color(0xFFD97706),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: const Color(0xFFD97706),
                thumbColor: const Color(0xFFD97706),
                inactiveTrackColor: DashboardPalette.border,
                trackHeight: 4,
              ),
              child: Slider(
                min: 1,
                max: 100,
                value: group.currentBrightness.toDouble().clamp(1, 100),
                onChanged: group.isExecuting
                    ? null
                    : (v) => notifier.setGroupBrightness(group.id, v.round()),
                onChangeEnd: group.isExecuting
                    ? null
                    : (v) => notifier.setGroupBrightness(
                        group.id,
                        v.round(),
                        immediate: true,
                      ),
              ),
            ),
          ),
          Text(
            '${group.currentBrightness}%',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: DashboardPalette.ink,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      );
    }

    final namesPreview = members.take(2).map((d) => d.name).join(' · ');
    return Text(
      namesPreview.isNotEmpty
          ? namesPreview
          : '${group.deviceCount} thiết bị liên kết',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: DashboardPalette.muted,
      ),
    );
  }
}

class _CompactActionBtn extends StatelessWidget {
  const _CompactActionBtn({
    required this.label,
    required this.bg,
    required this.fg,
    required this.border,
    required this.onTap,
  });

  final String label;
  final Color bg;
  final Color fg;
  final Color border;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}
