import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/localization/l10n_extensions.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/dashboard_theme.dart';
import '../../../core/services/backend_resolver.dart';
import '../../../core/widgets/state_views.dart';
import '../../authentication/presentation/auth_controller.dart';
import '../../devices/data/device_providers.dart';
import '../../devices/domain/device.dart';
import '../../devices/presentation/widgets/device_tile_card.dart';
import '../../groups/presentation/device_group_strip.dart';
import '../../recommendation/presentation/widgets/top_recommendation_banner.dart';
import '../../rooms/data/room_providers.dart';
import '../../rooms/domain/room.dart';
import '../../scene/data/scene_providers.dart';
import '../../scene/domain/scene.dart';
import '../../scene/presentation/scene_icons.dart';
import '../../voice/presentation/voice_assistant_sheet.dart';
import '../data/home_providers.dart';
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
  bool _favoritesOnly = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final devices = ref.watch(devicesControllerProvider);
    final mode = ref.watch(connectionModeControllerProvider);
    final session = ref.watch(authControllerProvider).session;
    final home = ref.watch(myHomesProvider).valueOrNull?.firstOrNull;
    final rooms = ref.watch(roomsProvider);
    final date = DateFormat(
      'EEEE, d MMMM',
      l10n.localeName,
    ).format(DateTime.now());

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
    final shownDevices = _favoritesOnly
        ? roomDevices.where((d) => d.isFavorite).toList()
        : roomDevices;

    return DashboardTheme(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 900;
            final hPad = constraints.maxWidth >= AppSpacing.tabletBreakpoint
                ? 24.0
                : 14.0;
            const sectionGap = SizedBox(height: 20);

            final header = _Header(
              date: date,
              name: session?.name ?? '',
              homeName: home?.name,
              mode: mode,
            );

            final deviceSection = KeyedSubtree(
              key: const ValueKey('home-devices'),
              child: devices.when(
                data: (_) => _DeviceSection(
                  devices: shownDevices,
                  hasDevices: items.isNotEmpty,
                  favoritesOnly: _favoritesOnly,
                  onFavoritesChanged: (value) => setState(() {
                    _favoritesOnly = value;
                  }),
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
            );
            final roomSection = _RoomsSection(
              key: const ValueKey('home-rooms'),
              selected: selectedRoom,
              rooms: rooms,
              devices: items,
              wide: isWide,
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
                          if (isWide)
                            _DashboardPair(
                              primary: hero,
                              secondary: roomSection,
                            )
                          else ...[
                            hero,
                            sectionGap,
                            roomSection,
                          ],
                          sectionGap,
                          const _QuickScenes(key: ValueKey('home-scenes')),
                          sectionGap,
                          if (isWide)
                            _DashboardPair(
                              primary: deviceSection,
                              secondary: const HomeEnergyCard(
                                key: ValueKey('home-energy'),
                              ),
                            )
                          else ...[
                            deviceSection,
                            sectionGap,
                            const HomeEnergyCard(key: ValueKey('home-energy')),
                          ],
                          sectionGap,
                          HomeRecentActivity(
                            key: const ValueKey('home-activity'),
                            homeId: home?.id,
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
    required this.date,
    required this.name,
    required this.homeName,
    required this.mode,
  });

  final String date;
  final String name;
  final String? homeName;
  final ConnectionMode mode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final greeting = switch (DateTime.now().hour) {
      < 12 => l10n.goodMorning(name),
      < 18 => l10n.goodAfternoon(name),
      _ => l10n.goodEvening(name),
    };
    final connectionLabel = switch (mode) {
      ConnectionMode.edge => l10n.localMode,
      ConnectionMode.cloud => l10n.cloudMode,
      ConnectionMode.offline => l10n.offline,
    };
    final online = mode != ConnectionMode.offline;
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const VoiceAssistantButton(),
        const SizedBox(width: 8),
        IconButton.filled(
          tooltip: 'Thêm thiết bị',
          onPressed: () => context.push('/add-device'),
          icon: const Icon(Icons.add_rounded),
          style: IconButton.styleFrom(minimumSize: const Size.square(48)),
        ),
        const SizedBox(width: 8),
        IconButton.outlined(
          tooltip: l10n.notifications,
          onPressed: () => context.go('/profile/notifications'),
          icon: const Icon(Icons.notifications_none_rounded),
          style: IconButton.styleFrom(
            backgroundColor: DashboardPalette.surface,
            side: const BorderSide(color: DashboardPalette.border),
            minimumSize: const Size.square(48),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filledTonal(
          tooltip: l10n.profile,
          onPressed: () => context.go('/profile'),
          style: IconButton.styleFrom(
            backgroundColor: DashboardPalette.accentSoft,
            foregroundColor: DashboardPalette.accent,
            minimumSize: const Size.square(48),
          ),
          icon: Text(
            name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
            style: theme.textTheme.titleMedium?.copyWith(
              color: DashboardPalette.accent,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );

    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          date,
          style: theme.textTheme.bodySmall?.copyWith(
            color: DashboardPalette.muted,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          name.trim().isEmpty ? l10n.home : greeting,
          style: theme.textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (homeName?.trim().isNotEmpty == true)
              _StatusPill(
                icon: Icons.home_outlined,
                label: homeName!,
                color: DashboardPalette.ink,
                background: DashboardPalette.surface,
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
      builder: (context, constraints) {
        if (constraints.maxWidth >= 620) {
          return Row(
            children: [
              Expanded(child: title),
              const SizedBox(width: AppSpacing.md),
              actions,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [const Spacer(), actions]),
            const SizedBox(height: AppSpacing.md),
            title,
          ],
        );
      },
    );
  }
}

class _RoomsSection extends StatelessWidget {
  const _RoomsSection({
    required this.selected,
    required this.rooms,
    required this.devices,
    required this.wide,
    required this.onSelected,
    super.key,
  });

  final String? selected;
  final List<Room> rooms;
  final List<Device> devices;
  final bool wide;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final unassigned = devices.where((d) => d.roomId.isEmpty);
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
          room.deviceCount,
          room.activeCount,
          _roomIcon(room.slug),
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
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: DashboardPalette.muted,
                        ),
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
            Expanded(child: _SectionLabel(label: l10n.rooms)),
            TextButton.icon(
              onPressed: () => context.go('/rooms'),
              icon: const Icon(Icons.chevron_right_rounded, size: 18),
              iconAlignment: IconAlignment.end,
              label: Text(l10n.viewAll),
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
                  SizedBox(width: 180, child: card),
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
    required this.hasDevices,
    required this.favoritesOnly,
    required this.onFavoritesChanged,
  });

  final List<Device> devices;
  final bool hasDevices;
  final bool favoritesOnly;
  final ValueChanged<bool> onFavoritesChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final active = devices.where((d) => d.isOn).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Thiết bị', style: theme.textTheme.titleLarge),
            ),
            TextButton.icon(
              onPressed: () => context.go('/rooms'),
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.chevron_right_rounded, size: 18),
              label: Text(l10n.viewAll),
            ),
          ],
        ),
        if (hasDevices)
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '$active/${devices.length} ${l10n.deviceOn.toLowerCase()}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: DashboardPalette.muted,
                ),
              ),
              FilterChip(
                avatar: const Icon(Icons.star_outline_rounded, size: 17),
                label: Text(l10n.favoriteDevices),
                selected: favoritesOnly,
                onSelected: onFavoritesChanged,
              ),
            ],
          ),
        const SizedBox(height: 8),
        if (devices.isEmpty)
          DashboardSurface(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  !hasDevices
                      ? l10n.emptyTitle
                      : favoritesOnly
                      ? 'Chưa có thiết bị yêu thích'
                      : 'Phòng này chưa có thiết bị',
                  textAlign: TextAlign.center,
                ),
                if (!hasDevices || favoritesOnly)
                  TextButton(
                    onPressed: !hasDevices
                        ? () => context.push('/add-device')
                        : () => onFavoritesChanged(false),
                    child: Text(!hasDevices ? 'Thêm thiết bị' : l10n.viewAll),
                  ),
              ],
            ),
          )
        else
          DeviceMasonryGrid(
            devices: devices,
            minColumnWidth: 136,
            tileHeight: 210,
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
    return Text(label, style: Theme.of(context).textTheme.titleMedium);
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
  const _QuickScenes({super.key});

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
    final l10n = context.l10n;
    final scenesAsync = ref.watch(scenesListProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _SectionLabel(label: l10n.quickScenes)),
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
                for (final scene in scenes.where((scene) => scene.enabled)) ...[
                  _SceneButton(
                    icon: SceneIcons.getIcon(scene.icon),
                    label: scene.name,
                    detail:
                        scene.description ??
                        '${scene.actions.length} hành động',
                    isExecuting: _executingSceneId == scene.id,
                    onTap: _executingSceneId == null
                        ? () => _executeScene(scene)
                        : null,
                  ),
                  const SizedBox(width: 12),
                ],
                _SceneButton(
                  onTap: () => context.go('/scenes'),
                  label: l10n.sceneAdd,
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
    final theme = Theme.of(context);
    return SizedBox(
      width: 180,
      child: DashboardSurface(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: DashboardPalette.accentSoft,
              child: isExecuting
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(icon, color: DashboardPalette.accent, size: 21),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  if (isExecuting || detail?.isNotEmpty == true)
                    Text(
                      isExecuting ? 'Đang chạy…' : detail!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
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
