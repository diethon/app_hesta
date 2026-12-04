import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/glass_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/state_views.dart';
import '../../home/data/home_providers.dart';
import '../data/member_repository.dart';
import '../domain/member_models.dart';
import 'members_screen.dart';

/// Phân quyền chi tiết của một thành viên: toàn bộ nhà hoặc tuỳ chỉnh theo
/// phòng (Không / Xem / Điều khiển) và ghi đè riêng từng thiết bị.
/// Tương đương `AccessEditor` trên web.
class MemberAccessScreen extends ConsumerWidget {
  const MemberAccessScreen({required this.userId, super.key});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(memberAccessProvider(userId));
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: access.when(
        loading: () => Column(
          children: [
            _bar(context, null),
            const Expanded(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.screen),
                child: GlassListSkeleton(itemHeight: 72),
              ),
            ),
          ],
        ),
        error: (error, _) => Column(
          children: [
            _bar(context, null),
            Expanded(
              child: ErrorView(
                message: errorText(error),
                onRetry: () => ref.invalidate(memberAccessProvider(userId)),
              ),
            ),
          ],
        ),
        data: (detail) => _AccessEditor(
          key: ValueKey(detail.version),
          userId: userId,
          detail: detail,
        ),
      ),
    );
  }
}

Widget _bar(BuildContext context, String? name, {List<Widget>? actions}) =>
    GlassAppBar(
      title: 'Phân quyền',
      subtitle: name,
      actions: actions ?? const [],
      onBack: () => context.canPop() ? context.pop() : context.go('/members'),
    );

/// `null` trong map thiết bị = kế thừa quyền phòng.
class _AccessEditor extends ConsumerStatefulWidget {
  const _AccessEditor({required this.userId, required this.detail, super.key});

  final String userId;
  final MemberAccessDetail detail;

  @override
  ConsumerState<_AccessEditor> createState() => _AccessEditorState();
}

class _AccessEditorState extends ConsumerState<_AccessEditor> {
  late AccessScope _scope;
  late Map<String, AccessLevel> _rooms;
  late Map<String, AccessLevel?> _devices;
  final Set<String> _expanded = {};
  bool _saving = false;

  MemberAccessDetail get _d => widget.detail;

  bool get _editable => !_d.readOnly && _d.role != MemberRole.owner;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    _scope = _d.scope;
    _rooms = {for (final r in _d.rooms) r.roomId: r.level};
    _devices = {for (final d in _d.devices) d.deviceId: d.overrideLevel};
  }

  AccessLevel _initialRoom(String roomId) => _d.rooms
      .firstWhere(
        (r) => r.roomId == roomId,
        orElse: () => MemberRoomAccess(
          roomId: roomId,
          roomName: '',
          level: AccessLevel.none,
        ),
      )
      .level;

  AccessLevel _effective(MemberDeviceAccess dev) {
    if (_scope == AccessScope.all) return AccessLevel.control;
    final o = _devices[dev.deviceId];
    if (o != null) return o;
    return _rooms[dev.roomId] ?? AccessLevel.none;
  }

  AccessLevel _initialEffective(MemberDeviceAccess dev) {
    if (_d.scope == AccessScope.all) return AccessLevel.control;
    return dev.overrideLevel ??
        (dev.roomId == null ? AccessLevel.none : _initialRoom(dev.roomId!));
  }

  bool get _dirty {
    if (_scope != _d.scope) return true;
    if (_scope == AccessScope.all) return false;
    for (final r in _d.rooms) {
      if (_rooms[r.roomId] != r.level) return true;
    }
    for (final d in _d.devices) {
      if (_devices[d.deviceId] != d.overrideLevel) return true;
    }
    return false;
  }

  bool get _reducing {
    if (_d.scope == AccessScope.all && _scope == AccessScope.custom) {
      return true;
    }
    if (_scope == AccessScope.all) return false;
    for (final r in _d.rooms) {
      if ((_rooms[r.roomId] ?? AccessLevel.none).rank < r.level.rank) {
        return true;
      }
    }
    for (final d in _d.devices) {
      if (_effective(d).rank < _initialEffective(d).rank) return true;
    }
    return false;
  }

  Future<void> _save() async {
    if (!_dirty || _saving) return;
    if (_reducing) {
      final ok = await showDialog<bool>(
        context: context,
        useRootNavigator: true,
        builder: (dialogContext) => GlassDialog(
          title: 'Giảm quyền của ${_d.fullName}?',
          icon: Icons.warning_amber_rounded,
          iconColor: AppColors.auroraWarning,
          content: const Text(
            'Một số phòng hoặc thiết bị sẽ bị hạn chế. Thành viên sẽ không còn '
            'điều khiển được những thiết bị này ngay sau khi lưu.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Huỷ'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Vẫn lưu'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final homeId = ref.read(currentHomeIdProvider);
    if (homeId == null) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(memberRepositoryProvider)
          .updateAccess(
            homeId,
            widget.userId,
            MemberAccessUpdate(
              scope: _scope,
              version: _d.version,
              rooms: Map.of(_rooms),
              deviceOverrides: {
                for (final e in _devices.entries)
                  if (e.value != null) e.key: e.value!,
              },
            ),
          );
      ref
        ..invalidate(homeMembersProvider)
        ..invalidate(memberAccessProvider(widget.userId));
      if (mounted) showMemberSnack(context, 'Đã cập nhật quyền truy cập.');
    } catch (e) {
      if (mounted) {
        showMemberSnack(context, errorText(e), error: true);
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.62);
    final devicesByRoom = <String, List<MemberDeviceAccess>>{};
    final unassigned = <MemberDeviceAccess>[];
    for (final d in _d.devices) {
      if (d.roomId != null && _rooms.containsKey(d.roomId)) {
        devicesByRoom.putIfAbsent(d.roomId!, () => []).add(d);
      } else {
        unassigned.add(d);
      }
    }

    return Column(
      children: [
        _bar(
          context,
          _d.fullName,
          actions: [
            if (_editable && _dirty)
              GlassIconButton(
                icon: Icons.undo_rounded,
                tooltip: 'Hoàn tác',
                onTap: () => setState(_reset),
              ),
          ],
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              AppSpacing.lg,
              AppSpacing.screen,
              AppSpacing.navClearance + 40,
            ),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!_editable)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.md),
                          child: _Banner(
                            text: _d.role == MemberRole.owner
                                ? 'Chủ nhà luôn có toàn quyền, không cần phân quyền.'
                                : 'Bạn chỉ có quyền xem cấu hình này.',
                          ),
                        ),
                      GlassContainer(
                        radius: AppRadius.hero,
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        shadows: GlassTokens.shadowSoft,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Phạm vi truy cập',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _scope == AccessScope.all
                                  ? 'Điều khiển mọi phòng và thiết bị, kể cả thiết bị thêm sau này.'
                                  : 'Chỉ những phòng/thiết bị được cấp quyền bên dưới.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: muted,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            IgnorePointer(
                              ignoring: !_editable,
                              child: GlassSegmentedControl(
                                segments: const [
                                  GlassSegment(
                                    label: 'Toàn bộ nhà',
                                    icon: Icons.home_outlined,
                                  ),
                                  GlassSegment(
                                    label: 'Tuỳ chỉnh',
                                    icon: Icons.tune_rounded,
                                  ),
                                ],
                                selectedIndex: _scope == AccessScope.all
                                    ? 0
                                    : 1,
                                onChanged: (i) => setState(
                                  () => _scope = i == 0
                                      ? AccessScope.all
                                      : AccessScope.custom,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_scope == AccessScope.custom) ...[
                        const SizedBox(height: AppSpacing.lg),
                        _SectionLabel(
                          'Phòng (${_rooms.length})',
                          trailing: _editable && _rooms.isNotEmpty
                              ? PopupMenuButton<AccessLevel>(
                                  tooltip: 'Áp dụng cho tất cả',
                                  onSelected: (l) => setState(() {
                                    for (final k in _rooms.keys.toList()) {
                                      _rooms[k] = l;
                                    }
                                  }),
                                  itemBuilder: (_) => [
                                    for (final l in AccessLevel.values)
                                      PopupMenuItem(
                                        value: l,
                                        child: Text('Tất cả: ${l.label}'),
                                      ),
                                  ],
                                  child: Text(
                                    'Áp dụng tất cả',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: theme.colorScheme.primary,
                                        ),
                                  ),
                                )
                              : null,
                        ),
                        if (_rooms.isEmpty)
                          Text(
                            'Nhà chưa có phòng nào.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: muted,
                            ),
                          ),
                        for (final room in _d.rooms)
                          Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.sm,
                            ),
                            child: _RoomCard(
                              name: room.roomName,
                              level: _rooms[room.roomId] ?? AccessLevel.none,
                              editable: _editable,
                              expanded: _expanded.contains(room.roomId),
                              devices: devicesByRoom[room.roomId] ?? const [],
                              overrides: _devices,
                              onLevel: (l) =>
                                  setState(() => _rooms[room.roomId] = l),
                              onToggle: () => setState(() {
                                if (!_expanded.remove(room.roomId)) {
                                  _expanded.add(room.roomId);
                                }
                              }),
                              onDevice: (id, l) =>
                                  setState(() => _devices[id] = l),
                            ),
                          ),
                        if (unassigned.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.md),
                          const _SectionLabel('Thiết bị chưa gán phòng'),
                          GlassCard(
                            radius: AppRadius.card,
                            blur: GlassTokens.blurSm,
                            child: Column(
                              children: [
                                for (final d in unassigned)
                                  _DeviceRow(
                                    device: d,
                                    overrideLevel: _devices[d.deviceId],
                                    inherited: AccessLevel.none,
                                    editable: _editable,
                                    onChanged: (l) => setState(
                                      () => _devices[d.deviceId] = l,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                      if (_editable) ...[
                        const SizedBox(height: AppSpacing.xl),
                        AppButton(
                          label: _dirty ? 'Lưu thay đổi' : 'Chưa có thay đổi',
                          icon: Icons.check_rounded,
                          isLoading: _saving,
                          onPressed: _dirty && !_saving ? _save : null,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, color: color, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm, left: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                letterSpacing: 1.1,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

Color _levelColor(BuildContext context, AccessLevel level) => switch (level) {
  AccessLevel.control => AppColors.auroraMintOnLight,
  AccessLevel.view => Theme.of(context).colorScheme.primary,
  AccessLevel.none => Theme.of(
    context,
  ).colorScheme.onSurface.withValues(alpha: 0.45),
};

class _RoomCard extends StatelessWidget {
  const _RoomCard({
    required this.name,
    required this.level,
    required this.editable,
    required this.expanded,
    required this.devices,
    required this.overrides,
    required this.onLevel,
    required this.onToggle,
    required this.onDevice,
  });

  final String name;
  final AccessLevel level;
  final bool editable;
  final bool expanded;
  final List<MemberDeviceAccess> devices;
  final Map<String, AccessLevel?> overrides;
  final ValueChanged<AccessLevel> onLevel;
  final VoidCallback onToggle;
  final void Function(String deviceId, AccessLevel? level) onDevice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    final overrideCount = devices
        .where((d) => overrides[d.deviceId] != null)
        .length;
    return GlassCard(
      radius: AppRadius.card,
      blur: GlassTokens.blurSm,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, c) {
              final header = InkWell(
                onTap: devices.isEmpty ? null : onToggle,
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: _levelColor(
                          context,
                          level,
                        ).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Icon(
                        Icons.meeting_room_outlined,
                        color: _levelColor(context, level),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            [
                              '${devices.length} thiết bị',
                              if (overrideCount > 0) '$overrideCount ghi đè',
                            ].join(' · '),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (devices.isNotEmpty)
                      Icon(
                        expanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: muted,
                      ),
                  ],
                ),
              );
              final picker = IgnorePointer(
                ignoring: !editable,
                child: GlassSegmentedControl(
                  segments: [
                    for (final l in AccessLevel.values)
                      GlassSegment(label: l.label),
                  ],
                  selectedIndex: level.index,
                  onChanged: (i) => onLevel(AccessLevel.values[i]),
                ),
              );
              if (c.maxWidth >= 600) {
                return Row(
                  children: [
                    Expanded(child: header),
                    const SizedBox(width: AppSpacing.md),
                    SizedBox(width: 300, child: picker),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  const SizedBox(height: AppSpacing.sm),
                  picker,
                ],
              );
            },
          ),
          if (expanded && devices.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Divider(color: theme.dividerColor.withValues(alpha: 0.4)),
            for (final d in devices)
              _DeviceRow(
                device: d,
                overrideLevel: overrides[d.deviceId],
                inherited: level,
                editable: editable,
                onChanged: (l) => onDevice(d.deviceId, l),
              ),
          ],
        ],
      ),
    );
  }
}

class _DeviceRow extends StatelessWidget {
  const _DeviceRow({
    required this.device,
    required this.overrideLevel,
    required this.inherited,
    required this.editable,
    required this.onChanged,
  });

  final MemberDeviceAccess device;
  final AccessLevel? overrideLevel;
  final AccessLevel inherited;
  final bool editable;
  final ValueChanged<AccessLevel?> onChanged;

  @override
  Widget build(BuildContext context) {
    final effective = overrideLevel ?? inherited;
    final color = _levelColor(context, effective);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(Icons.devices_other_rounded, size: 20, color: color),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              device.deviceName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          PopupMenuButton<int>(
            enabled: editable,
            tooltip: 'Quyền thiết bị',
            onSelected: (i) => onChanged(i < 0 ? null : AccessLevel.values[i]),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: -1,
                child: Text('Theo phòng (${inherited.label})'),
              ),
              for (final l in AccessLevel.values)
                PopupMenuItem(value: l.index, child: Text(l.label)),
            ],
            child: GlassStatusPill(
              label: overrideLevel == null
                  ? 'Theo phòng · ${inherited.label}'
                  : effective.label,
              icon: overrideLevel == null
                  ? Icons.link_rounded
                  : Icons.edit_rounded,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
