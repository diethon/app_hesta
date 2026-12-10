import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/localization/l10n_extensions.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/dashboard_theme.dart';
import '../../../core/services/backend_resolver.dart';
import '../../../core/widgets/state_views.dart';
import '../../authentication/presentation/auth_controller.dart';
import '../../devices/data/device_providers.dart';
import '../../devices/domain/device.dart';
import '../../devices/presentation/dashboard_devices_screen.dart';
import '../../devices/presentation/widgets/device_tile_card.dart';
import '../../groups/presentation/device_group_strip.dart';
import '../../recommendation/presentation/widgets/top_recommendation_banner.dart';
import '../../notifications/data/notification_providers.dart';
import '../../rooms/data/room_providers.dart';
import '../../rooms/domain/room.dart';
import '../../rooms/presentation/rooms_screen.dart' show RoomsScreen;
import '../../scene/data/scene_providers.dart';
import '../../scene/domain/scene.dart';
import '../../scene/presentation/scene_icons.dart';
import '../../voice/presentation/voice_assistant_sheet.dart';
import '../data/home_providers.dart';
import '../data/models/home_dto.dart';
import 'widgets/home_activity.dart';
import 'widgets/home_camera_preview.dart';
import 'widgets/home_energy_card.dart';

const _unassignedRoom = '__unassigned__';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String? _selectedRoomId;
  bool _turningOffLights = false;

  Future<void> _showDevices() async {
    final device = await Navigator.of(context, rootNavigator: true)
        .push<Device>(
          MaterialPageRoute(builder: (_) => const DashboardDevicesScreen()),
        );
    if (device != null && mounted) {
      context.go('/home/devices/${Uri.encodeComponent(device.id)}');
    }
  }

  Future<void> _turnOffAllLights() async {
    if (_turningOffLights) return;
    final devices = ref.read(devicesControllerProvider).valueOrNull ?? [];
    final lights = devices.where(_isActiveLight).toList();
    if (lights.isEmpty) {
      _showLightFeedback('Không có đèn nào đang bật.');
      return;
    }

    setState(() => _turningOffLights = true);
    final repository = ref.read(deviceRepositoryProvider);
    final controller = ref.read(devicesControllerProvider.notifier);
    try {
      final results = await Future.wait(
        lights.map((light) async {
          try {
            await repository.updateDeviceState(
              light.id,
              const DeviceCommand(isOn: false),
            );
            return true;
          } catch (_) {
            return false;
          }
        }),
      );
      if (!mounted || !controller.mounted) return;
      await controller.refresh();
      if (!mounted) return;
      final count = results.where((sent) => sent).length;
      _showLightFeedback(
        count == lights.length
            ? 'Đã gửi lệnh tắt $count đèn.'
            : 'Gửi lệnh tắt thành công cho $count/${lights.length} đèn.',
      );
    } finally {
      if (mounted) setState(() => _turningOffLights = false);
    }
  }

  void _showLightFeedback(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _showCreateHomeDialog(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tạo ngôi nhà mới'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 50,
          decoration: const InputDecoration(
            labelText: 'Tên ngôi nhà',
            hintText: 'VD: Căn hộ 1205, Nhà riêng…',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Tạo mới'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty || !context.mounted) return;
    try {
      await ref.read(homeActionsProvider).createHome(name);
      if (context.mounted) {
        _showLightFeedback('Đã tạo ngôi nhà "$name"');
      }
    } catch (e) {
      if (context.mounted) {
        _showLightFeedback('Không thể tạo ngôi nhà: $e');
      }
    }
  }

  Future<void> _showRenameHomeDialog(
    BuildContext context,
    WidgetRef ref,
    HomeDto target,
  ) async {
    final controller = TextEditingController(text: target.name);
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Đổi tên ngôi nhà'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 50,
          decoration: const InputDecoration(labelText: 'Tên mới'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty || name == target.name || !context.mounted) {
      return;
    }
    try {
      await ref.read(homeActionsProvider).renameHome(target.id, name);
      if (context.mounted) {
        _showLightFeedback('Đã đổi tên thành "$name"');
      }
    } catch (e) {
      if (context.mounted) {
        _showLightFeedback('Không thể đổi tên: $e');
      }
    }
  }

  static bool _isActiveLight(Device device) =>
      device.isOn &&
      (device.type == DeviceType.light || device.type == DeviceType.ledRgb);

  @override
  Widget build(BuildContext context) {
    final devices = ref.watch(devicesControllerProvider);
    final mode = ref.watch(connectionModeControllerProvider);
    final session = ref.watch(authControllerProvider).session;
    final homes = ref.watch(myHomesProvider).valueOrNull ?? const <HomeDto>[];
    final home = ref.watch(currentHomeProvider);
    final unreadCount =
        ref
            .watch(notificationsControllerProvider)
            .valueOrNull
            ?.where((n) => !n.read)
            .length ??
        0;
    final rooms = ref.watch(roomsProvider);

    final items = devices.valueOrNull ?? const <Device>[];
    final selectedRoom =
        _selectedRoomId == _unassignedRoom ||
            rooms.any((room) => room.id == _selectedRoomId)
        ? _selectedRoomId
        : null;
    final tv = items
        .where((device) => device.type == DeviceType.tv)
        .firstOrNull;
    final roomDevices = switch (selectedRoom) {
      null => items,
      _unassignedRoom => items.where((d) => d.roomId.isEmpty).toList(),
      final roomId => items.where((d) => d.roomId == roomId).toList(),
    };
    final favorites = roomDevices.where((d) => d.isFavorite).toList();
    final activeLights = items.where(_isActiveLight).length;

    return DashboardTheme(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 1100;
            final hPad = constraints.maxWidth >= AppSpacing.tabletBreakpoint
                ? 24.0
                : 16.0;
            final sectionGap = SizedBox(height: isWide ? 20 : 16);

            final header = _Header(
              name: session?.name ?? '',
              home: home,
              homes: homes,
              unreadCount: unreadCount,
              mode: mode,
              onSelectHome: (selected) {
                ref.read(selectedHomeIdProvider.notifier).state = selected.id;
                ref.invalidate(devicesControllerProvider);
                ref.invalidate(roomsProvider);
                ref.invalidate(scenesListProvider);
              },
              onCreateHome: () => _showCreateHomeDialog(context, ref),
              onRenameHome: (target) =>
                  _showRenameHomeDialog(context, ref, target),
            );

            final deviceSection = KeyedSubtree(
              key: const ValueKey('home-devices'),
              child: devices.when(
                data: (_) => _DeviceSection(
                  devices: favorites,
                  hasSelectedRoom: selectedRoom != null,
                  compact: constraints.maxWidth < 640,
                  onShowDevices: _showDevices,
                ),
                loading: () => const DashboardSurface(
                  padding: EdgeInsets.all(24),
                  child: SizedBox(height: 128, child: LoadingView()),
                ),
                error: (error, _) => SizedBox(
                  height: 192,
                  child: ErrorView(
                    message: error.toString(),
                    onRetry: () =>
                        ref.read(devicesControllerProvider.notifier).load(),
                  ),
                ),
              ),
            );

            final hero = HomeCameraPreview(
              key: const ValueKey('home-camera-preview'),
              devices: items,
              activeLights: activeLights,
              turningOffLights: _turningOffLights,
              onTurnOffAllLights: _turnOffAllLights,
            );
            final roomSection = _RoomsSection(
              key: const ValueKey('home-rooms'),
              selected: selectedRoom,
              rooms: rooms,
              devices: items,
              wide: isWide,
              compact: constraints.maxWidth < 640,
              onAddRoom: () => RoomsScreen.showCreateRoomDialog(context, ref),
              onSelected: (roomId) => setState(() => _selectedRoomId = roomId),
            );

            return CustomScrollView(
              slivers: [
                SliverSafeArea(
                  bottom: false,
                  sliver: SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      hPad,
                      AppSpacing.lg,
                      hPad,
                      AppSpacing.navClearance,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          header,
                          sectionGap,
                          const TopRecommendationBanner(),
                          if (isWide) ...[
                            _DashboardPair(
                              primary: hero,
                              secondary: roomSection,
                            ),
                            sectionGap,
                            _QuickScenes(
                              key: const ValueKey('home-scenes'),
                              turningOffLights: _turningOffLights,
                              onTurnOffAllLights: _turnOffAllLights,
                            ),
                            sectionGap,
                            _DashboardPair(
                              primary: deviceSection,
                              secondary: const HomeEnergyCard(
                                key: ValueKey('home-energy'),
                              ),
                            ),
                          ] else ...[
                            roomSection,
                            sectionGap,
                            deviceSection,
                            sectionGap,
                            _QuickScenes(
                              key: const ValueKey('home-scenes'),
                              turningOffLights: _turningOffLights,
                              onTurnOffAllLights: _turnOffAllLights,
                            ),
                            sectionGap,
                            hero,
                            sectionGap,
                            const HomeEnergyCard(key: ValueKey('home-energy')),
                          ],
                          sectionGap,
                          HomeRecentActivity(
                            key: const ValueKey('home-activity'),
                            homeId: home?.id,
                            onSeeAll: _showDevices,
                          ),
                          sectionGap,
                          const DeviceGroupStrip(),
                          _QuickAccess(tv: tv),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DashboardPair extends StatelessWidget {
  const _DashboardPair({required this.primary, required this.secondary});

  final Widget primary;
  final Widget secondary;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(flex: 2, child: primary),
      const SizedBox(width: 20),
      Expanded(child: secondary),
    ],
  );
}

// ─────────────────────────────────────────────────────────────────────
// Header: ngày, lời chào và thao tác nhanh
// ─────────────────────────────────────────────────────────────────────
class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.home,
    required this.homes,
    required this.unreadCount,
    required this.mode,
    required this.onSelectHome,
    required this.onCreateHome,
    required this.onRenameHome,
  });

  final String name;
  final HomeDto? home;
  final List<HomeDto> homes;
  final int unreadCount;
  final ConnectionMode mode;
  final ValueChanged<HomeDto> onSelectHome;
  final VoidCallback onCreateHome;
  final ValueChanged<HomeDto> onRenameHome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final givenName = name.trim().split(RegExp(r'\s+')).last;
    final greeting = switch (DateTime.now().hour) {
      < 12 => l10n.goodMorning(givenName),
      < 18 => l10n.goodAfternoon(givenName),
      _ => l10n.goodEvening(givenName),
    };
    final connectionLabel = switch (mode) {
      ConnectionMode.edge => l10n.localMode,
      ConnectionMode.cloud => l10n.cloudMode,
      ConnectionMode.offline => l10n.offline,
    };
    final online = mode != ConnectionMode.offline;
    final notifications = Badge(
      isLabelVisible: unreadCount > 0,
      label: Text(unreadCount > 99 ? '99+' : '$unreadCount'),
      backgroundColor: DashboardPalette.error,
      textColor: Colors.white,
      child: IconButton.outlined(
        tooltip: l10n.notifications,
        onPressed: () => context.go('/profile/notifications'),
        icon: const Icon(Icons.notifications_none_rounded),
        style: IconButton.styleFrom(
          backgroundColor: DashboardPalette.surface,
          side: const BorderSide(color: DashboardPalette.border),
        ),
      ),
    );
    final avatar = IconButton.filledTonal(
      tooltip: l10n.profile,
      onPressed: () => context.go('/profile'),
      style: IconButton.styleFrom(
        backgroundColor: DashboardPalette.accentSoft,
        foregroundColor: DashboardPalette.accent,
      ),
      icon: Text(
        givenName.isEmpty ? '?' : givenName.characters.first.toUpperCase(),
        style: theme.textTheme.titleMedium?.copyWith(
          color: DashboardPalette.accent,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    final homeName = home?.name.trim();
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          givenName.isEmpty ? l10n.home : greeting,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (homeName != null && homeName.isNotEmpty)
              _HomeSwitcherPill(
                label: homeName,
                homes: homes,
                activeId: home?.id,
                onSelect: onSelectHome,
                onCreate: onCreateHome,
                onRename: onRenameHome,
              ),
            _StatusPill(
              icon: Icons.circle,
              label: connectionLabel,
              color: online
                  ? DashboardPalette.positive
                  : DashboardPalette.warning,
              background: online
                  ? DashboardPalette.positiveSoft
                  : DashboardPalette.warningSoft,
            ),
          ],
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: title),
          const SizedBox(width: AppSpacing.xs),
          if (constraints.maxWidth >= 360) ...[
            const VoiceAssistantButton(),
            const SizedBox(width: AppSpacing.xs),
          ],
          if (constraints.maxWidth >= 620) ...[
            IconButton.filled(
              tooltip: 'Thêm thiết bị',
              onPressed: () => context.push('/add-device'),
              icon: const Icon(Icons.add_rounded),
            ),
            const SizedBox(width: AppSpacing.xs),
          ],
          notifications,
          const SizedBox(width: AppSpacing.xs),
          avatar,
        ],
      ),
    );
  }
}

class _HomeSwitcherPill extends StatelessWidget {
  const _HomeSwitcherPill({
    required this.label,
    required this.homes,
    required this.activeId,
    required this.onSelect,
    required this.onCreate,
    required this.onRename,
  });

  final String label;
  final List<HomeDto> homes;
  final String? activeId;
  final ValueChanged<HomeDto> onSelect;
  final VoidCallback onCreate;
  final ValueChanged<HomeDto> onRename;

  void _openSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Danh sách ngôi nhà',
                style: Theme.of(sheetCtx).textTheme.titleMedium?.copyWith(
                  color: DashboardPalette.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final item in homes)
              ListTile(
                leading: Icon(
                  Icons.home_outlined,
                  color: item.id == activeId
                      ? DashboardPalette.accent
                      : DashboardPalette.muted,
                ),
                title: Text(
                  item.name,
                  style: TextStyle(
                    fontWeight: item.id == activeId
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: item.id == activeId
                        ? DashboardPalette.accent
                        : DashboardPalette.ink,
                  ),
                ),
                trailing: item.role?.toUpperCase() == 'OWNER'
                    ? IconButton(
                        tooltip: 'Đổi tên nhà',
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        onPressed: () {
                          Navigator.of(sheetCtx).pop();
                          onRename(item);
                        },
                      )
                    : (item.id == activeId
                          ? const Icon(
                              Icons.check_rounded,
                              color: DashboardPalette.accent,
                            )
                          : null),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  onSelect(item);
                },
              ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(
                Icons.add_rounded,
                color: DashboardPalette.accent,
              ),
              title: const Text(
                'Tạo ngôi nhà mới',
                style: TextStyle(
                  color: DashboardPalette.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                onCreate();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: DashboardPalette.ink,
      fontWeight: FontWeight.w600,
    );
    return Material(
      color: DashboardPalette.surface,
      shape: const StadiumBorder(
        side: BorderSide(color: DashboardPalette.border),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: homes.isEmpty ? onCreate : () => _openSheet(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.home_outlined,
                size: 14,
                color: DashboardPalette.accent,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
              const SizedBox(width: 2),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 15,
                color: DashboardPalette.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoomsSection extends StatelessWidget {
  const _RoomsSection({
    required this.selected,
    required this.rooms,
    required this.devices,
    required this.wide,
    required this.compact,
    required this.onAddRoom,
    required this.onSelected,
    super.key,
  });

  final String? selected;
  final List<Room> rooms;
  final List<Device> devices;
  final bool wide;
  final bool compact;
  final VoidCallback onAddRoom;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final unassigned = devices.where((d) => d.roomId.isEmpty);
    final devicesByRoom = <String, List<Device>>{};
    for (final device in devices) {
      (devicesByRoom[device.roomId] ??= []).add(device);
    }
    final entries = <(String?, String, int, int, IconData)>[
      (
        null,
        'Tất cả phòng',
        devices.length,
        devices.where((d) => d.isOn).length,
        Icons.home_outlined,
      ),
      for (final room in rooms)
        (
          room.id,
          room.name,
          devicesByRoom[room.id]?.length ?? 0,
          devicesByRoom[room.id]?.where((d) => d.isOn).length ?? 0,
          _roomIcon('${room.slug} ${room.name}'.toLowerCase()),
        ),
      if (unassigned.isNotEmpty)
        (
          _unassignedRoom,
          'Chưa phân phòng',
          unassigned.length,
          unassigned.where((d) => d.isOn).length,
          Icons.door_front_door_outlined,
        ),
    ];
    final cards = [
      for (final (id, name, count, active, icon) in entries)
        if (compact)
          ChoiceChip(
            label: Text(name),
            avatar: Icon(
              icon,
              size: 16,
              color: selected == id ? Colors.white : DashboardPalette.accent,
            ),
            selected: selected == id,
            showCheckmark: false,
            selectedColor: DashboardPalette.accent,
            backgroundColor: DashboardPalette.surface,
            side: const BorderSide(color: DashboardPalette.border),
            shape: const StadiumBorder(),
            labelStyle: TextStyle(
              color: selected == id ? Colors.white : DashboardPalette.ink,
              fontWeight: FontWeight.w600,
            ),
            onSelected: (_) => onSelected(id),
          )
        else
          Semantics(
            selected: selected == id,
            button: true,
            child: DashboardSurface(
              color: selected == id
                  ? DashboardPalette.accentSoft
                  : DashboardPalette.surface,
              padding: const EdgeInsets.all(12),
              onTap: () => onSelected(id),
              child: Row(
                children: [
                  Icon(icon, color: DashboardPalette.accent, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          active > 0
                              ? '$count thiết bị · $active đang bật'
                              : '$count thiết bị',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: DashboardPalette.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
    ];

    final section = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _SectionLabel(label: l10n.rooms),
            ),
            TextButton.icon(
              onPressed: onAddRoom,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Thêm'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (wide)
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 325),
            child: ListView.separated(
              primary: false,
              shrinkWrap: true,
              itemCount: cards.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, index) => cards[index],
            ),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                for (final (index, card) in cards.indexed) ...[
                  if (index > 0) const SizedBox(width: 8),
                  if (compact) card else SizedBox(width: 175, child: card),
                ],
              ],
            ),
          ),
      ],
    );
    return wide ? DashboardSurface(child: section) : section;
  }

  static IconData _roomIcon(String name) {
    if (name.contains('khách') || name.contains('living')) {
      return Icons.weekend_outlined;
    }
    if (name.contains('ngủ') || name.contains('bed')) {
      return Icons.bed_outlined;
    }
    if (name.contains('bếp') || name.contains('kitchen')) {
      return Icons.restaurant_outlined;
    }
    if (name.contains('tắm') || name.contains('bath')) {
      return Icons.bathtub_outlined;
    }
    return Icons.door_front_door_outlined;
  }
}

// ─────────────────────────────────────────────────────────────────────
// Lưới thiết bị bento
// ─────────────────────────────────────────────────────────────────────

class _DeviceSection extends StatelessWidget {
  const _DeviceSection({
    required this.devices,
    required this.hasSelectedRoom,
    required this.compact,
    required this.onShowDevices,
  });

  final List<Device> devices;
  final bool hasSelectedRoom;
  final bool compact;
  final VoidCallback onShowDevices;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _SectionLabel(label: l10n.favoriteDevices)),
            TextButton.icon(
              onPressed: onShowDevices,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.chevron_right_rounded, size: 18),
              label: Text(l10n.viewAll),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (devices.isEmpty)
          DashboardSurface(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.grid_view_rounded,
                  color: DashboardPalette.muted,
                ),
                const SizedBox(height: 8),
                Text(
                  'Chưa có thiết bị yêu thích',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  hasSelectedRoom
                      ? 'Phòng đã chọn chưa có thiết bị yêu thích.'
                      : 'Chọn biểu tượng ngôi sao trong danh sách Thiết bị để ghim thiết bị lên Home.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: DashboardPalette.muted,
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: onShowDevices,
                  child: const Text('Đến danh sách thiết bị'),
                ),
              ],
            ),
          )
        else
          DeviceMasonryGrid(
            devices: devices,
            minColumnWidth: 136,
            tileHeight: compact ? 162 : 176,
            dashboard: true,
            onOpen: (device) =>
                context.go('/home/devices/${Uri.encodeComponent(device.id)}'),
          ),
      ],
    );
  }
}

/// Các lối tắt riêng của ứng dụng được giữ ngay dưới các khối tổng quan.
class _QuickAccess extends StatelessWidget {
  const _QuickAccess({required this.tv});

  final Device? tv;

  @override
  Widget build(BuildContext context) {
    return DashboardSurface(
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        title: Text(context.l10n.quickAccess),
        children: [
          const _QuickAccessGrid(),
          const SizedBox(height: 8),
          _RemoteShortcut(tv: tv),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      label,
      style: theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _QuickAccessGrid extends StatelessWidget {
  const _QuickAccessGrid();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return DashboardSurface(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(
              Icons.add_circle_outline_rounded,
              color: DashboardPalette.accent,
            ),
            title: const Text('Thêm thiết bị'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push('/add-device'),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(
              Icons.mic_none_rounded,
              color: DashboardPalette.accent,
            ),
            title: const Text('Điều khiển giọng nói'),
            trailing: const VoiceAssistantButton(),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(
              Icons.auto_awesome_outlined,
              color: DashboardPalette.accent,
            ),
            title: Text(l10n.automations),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push('/automation'),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(
              Icons.layers_outlined,
              color: DashboardPalette.accent,
            ),
            title: const Text('Kịch bản'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push('/scenes'),
          ),
        ],
      ),
    );
  }
}

class _RemoteShortcut extends StatelessWidget {
  const _RemoteShortcut({required this.tv});

  final Device? tv;

  @override
  Widget build(BuildContext context) {
    final tv = this.tv;
    return DashboardSurface(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: ListTile(
        leading: const Icon(
          Icons.settings_remote_outlined,
          color: DashboardPalette.accent,
        ),
        title: const Text('Điều khiển TV'),
        subtitle: Text(
          tv == null
              ? 'Chưa kết nối TV'
              : '${tv.name} · ${tv.isOn ? context.l10n.deviceOn : context.l10n.deviceOff}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () {
          if (tv == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Chưa có TV nào trong nhà. Hãy thêm thiết bị TV.',
                ),
              ),
            );
            return;
          }
          context.push('/remote/${tv.id}');
        },
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.icon,
    required this.label,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w600);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(32),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: icon == Icons.circle ? 7 : 14, color: color),
            const SizedBox(width: 5),
            Flexible(child: Text(label, style: style)),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Quick Scenes
// ─────────────────────────────────────────────────────────────────────
class _QuickScenes extends ConsumerStatefulWidget {
  const _QuickScenes({
    required this.turningOffLights,
    required this.onTurnOffAllLights,
    super.key,
  });

  final bool turningOffLights;
  final VoidCallback onTurnOffAllLights;

  @override
  ConsumerState<_QuickScenes> createState() => _QuickScenesState();
}

class _QuickScenesState extends ConsumerState<_QuickScenes> {
  String? _executingSceneId;

  Future<void> _executeScene(Scene scene) async {
    // Like the web: one scene at a time from Home.
    if (_executingSceneId != null) return;
    setState(() => _executingSceneId = scene.id);
    final error = await ref
        .read(scenesListProvider.notifier)
        .executeScene(scene.id);

    if (mounted) {
      setState(() => _executingSceneId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error ?? 'Đã kích hoạt kịch bản: ${scene.name}'),
          backgroundColor: error == null
              ? DashboardPalette.positive
              : Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scenesAsync = ref.watch(scenesListProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: _SectionLabel(label: 'Kịch bản nhanh'),
            ),
            TextButton.icon(
              onPressed: () => context.go('/scenes'),
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.chevron_right_rounded, size: 18),
              label: const Text('Quản lý'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        scenesAsync.when(
          data: (scenes) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                for (final scene in scenes) ...[
                  _SceneButton(
                    icon: SceneIcons.getIcon(scene.icon),
                    label: scene.name,
                    detail: scene.enabled
                        ? scene.description ??
                              '${scene.actions.length} hành động'
                        : 'Đang tắt',
                    isExecuting: _executingSceneId == scene.id,
                    onTap: scene.enabled && _executingSceneId == null
                        ? () => _executeScene(scene)
                        : null,
                  ),
                  const SizedBox(width: 12),
                ],
                _SceneButton(
                  onTap: widget.turningOffLights
                      ? null
                      : widget.onTurnOffAllLights,
                  label: 'Tắt hết đèn',
                  detail: 'Tiết kiệm điện',
                  icon: Icons.power_settings_new_rounded,
                  isExecuting: widget.turningOffLights,
                ),
                const SizedBox(width: 12),
                _SceneButton(
                  onTap: () => context.go('/scenes'),
                  label: 'Tạo kịch bản',
                  detail: 'Tự động hóa',
                  icon: Icons.add_rounded,
                ),
              ],
            ),
          ),
          loading: () => const SizedBox(
            height: 72,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, _) => TextButton(
            onPressed: () => ref.invalidate(scenesListProvider),
            child: const Text('Thử tải lại kịch bản'),
          ),
        ),
      ],
    );
  }
}

class _SceneButton extends StatelessWidget {
  const _SceneButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.detail,
    this.isExecuting = false,
  });

  final IconData icon;
  final String label;
  final String? detail;
  final bool isExecuting;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return _SceneButtonBody(
      icon: icon,
      label: label,
      detail: detail,
      isExecuting: isExecuting,
      onTap: onTap,
    );
  }
}

class _SceneButtonBody extends StatelessWidget {
  const _SceneButtonBody({
    required this.icon,
    required this.label,
    required this.onTap,
    this.detail,
    this.isExecuting = false,
  });

  final IconData icon;
  final String label;
  final String? detail;
  final bool isExecuting;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DashboardSurface(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 132, maxWidth: 184),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 17,
              backgroundColor: DashboardPalette.accentSoft,
              child: isExecuting
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(icon, color: DashboardPalette.accent, size: 18),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (isExecuting || detail?.isNotEmpty == true)
                    Text(
                      isExecuting ? 'Đang chạy…' : detail!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        color: DashboardPalette.muted,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
