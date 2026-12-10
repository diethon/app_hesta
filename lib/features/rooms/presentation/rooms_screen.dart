import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/localization/l10n_extensions.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/glass_tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../authentication/data/auth_providers.dart' show kUseMockData;
import '../../devices/presentation/device_visuals.dart';
import '../../groups/data/device_group_providers.dart';
import '../../groups/presentation/widgets/device_group_editor_sheet.dart';
import '../../home/data/home_providers.dart';
import '../data/room_providers.dart';
import '../domain/room.dart';

class RoomsScreen extends ConsumerWidget {
  const RoomsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final rooms = ref.watch(roomsProvider);
    final groups = ref.watch(deviceGroupsControllerProvider).groups;
    final totalDevices = rooms.fold<int>(0, (sum, r) => sum + r.deviceCount);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: false,
            elevation: 0,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            automaticallyImplyLeading: false,
            toolbarHeight: 68,
            flexibleSpace: GlassAppBar(
              centerTitle: false,
              title: l10n.appName,
              actions: [
                GlassIconButton(
                  icon: Icons.create_new_folder_outlined,
                  tooltip: 'Tạo phòng mới',
                  onTap: () => showCreateRoomDialog(context, ref),
                ),
                GlassIconButton(
                  icon: Icons.add_rounded,
                  tooltip: 'Add Device',
                  onTap: () => context.push('/add-device'),
                ),
                GlassIconButton(
                  icon: Icons.notifications_outlined,
                  tooltip: l10n.notifications,
                  onTap: () => context.go('/profile/notifications'),
                ),
              ],
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.lg,
              AppSpacing.xl,
              AppSpacing.navClearance,
            ),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Text(l10n.yourRooms, style: theme.textTheme.displaySmall),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  l10n.totalDevicesConnected(totalDevices),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                GlassCard(
                  radius: AppRadius.lg,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  onTap: () => context.push('/groups'),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.14,
                          ),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Icon(
                          Icons.layers_rounded,
                          color: theme.colorScheme.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm + 4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Nhóm thiết bị',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${groups.length} nhóm điều khiển hàng loạt',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.62,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tạo nhóm thiết bị mới',
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        icon: const Icon(Icons.add_circle_outline_rounded),
                        onPressed: () => showDeviceGroupEditorSheet(context),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = constraints.maxWidth >= 1000
                        ? 3
                        : (constraints.maxWidth >= 600 ? 2 : 1);
                    final width =
                        (constraints.maxWidth - AppSpacing.md * (cols - 1)) /
                        cols;
                    return Wrap(
                      spacing: AppSpacing.md,
                      runSpacing: AppSpacing.md,
                      children: [
                        for (final room in rooms)
                          SizedBox(
                            width: width,
                            child: _RoomCard(room: room),
                          ),
                      ],
                    );
                  },
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> showCreateRoomDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    // Sheet tự giữ TextEditingController và chỉ dispose khi đã gỡ khỏi cây widget:
    // tránh lỗi '_dependents.isEmpty' khi chạm ra ngoài để đóng (TextField vẫn còn
    // trong animation đóng mà controller đã bị dispose).
    final result = await showModalBottomSheet<({String name, String icon})>(
      useRootNavigator: true,
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => const _CreateRoomSheet(),
    );
    if (result == null || !context.mounted) return;
    final roomName = result.name;
    final selectedIcon = result.icon;

    final homeId =
        ref.read(currentHomeIdProvider) ?? (kUseMockData ? 'mock-home-1' : '');
    if (homeId.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.auroraError,
            content: Text('Chưa xác định được ngôi nhà hiện tại.'),
          ),
        );
      }
      return;
    }

    try {
      await ref
          .read(roomRepositoryProvider)
          .createRoom(homeId: homeId, name: roomName, icon: selectedIcon);
      ref.invalidate(roomsForHomeProvider(homeId));
      ref.invalidate(remoteRoomsProvider);
      ref.invalidate(roomsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.auroraMintOnLight,
            content: Text('Đã tạo phòng "$roomName"'),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.auroraError,
            content: Text('Không thể tạo phòng: $e'),
          ),
        );
      }
    }
  }
}

class _RoomCard extends StatelessWidget {
  const _RoomCard({required this.room});
  final Room room;

  // Màu nhấn + icon theo phòng để card không đơn điệu.
  static const _roomConfig = <String, (Color, IconData)>{
    'living-room': (AppColors.auroraAccent, Icons.weekend_outlined),
    'bedroom': (AppColors.orbViolet, Icons.bed_outlined),
    'kitchen': (AppColors.auroraWarning, Icons.kitchen_outlined),
    'garage': (AppColors.orbAzure, Icons.garage_outlined),
    'bathroom': (AppColors.orbTeal, Icons.bathtub_outlined),
    'garden': (AppColors.auroraMint, Icons.nature_outlined),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final isDark = theme.brightness == Brightness.dark;
    final canonical = DeviceVisuals.canonicalRoomType(
      room.slug.isNotEmpty ? room.slug : room.name,
    );
    final config =
        _roomConfig[canonical] ??
        (theme.colorScheme.primary, Icons.meeting_room_outlined);
    final tint = config.$1;
    final icon = config.$2;
    final hasActive = room.activeCount > 0;
    final mint = isDark ? AppColors.auroraMint : AppColors.auroraMintOnLight;

    final image = DeviceVisuals.roomCardImage(
      room.slug.isNotEmpty ? room.slug : room.name,
    );

    return GlassCard(
      onTap: () => context.push('/rooms/${room.id}'),
      radius: AppRadius.card,
      padding: EdgeInsets.zero,
      active: hasActive,
      shadows: hasActive ? GlassTokens.glow(tint, intensity: 0.25) : null,
      semanticLabel: room.name,
      child: SizedBox(
        height: 220,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Ảnh phòng full-bleed; fallback vệt màu + icon nếu thiếu ảnh.
              if (image != null)
                Image.asset(image, fit: BoxFit.cover)
              else ...[
                Positioned(
                  right: -30,
                  top: -30,
                  child: Container(
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          tint.withValues(alpha: isDark ? 0.35 : 0.3),
                          tint.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: AppSpacing.md,
                  top: AppSpacing.md,
                  child: Icon(
                    icon,
                    size: 56,
                    color: tint.withValues(alpha: isDark ? 0.8 : 0.9),
                  ),
                ),
              ],
              // Scrim tối dần ở đáy để chữ trắng đủ contrast trên ảnh.
              if (image != null)
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.35, 0.7, 1],
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.35),
                        Colors.black.withValues(alpha: 0.75),
                      ],
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      room.name,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: image != null ? Colors.white : null,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: hasActive
                                ? mint
                                : (image != null
                                      ? Colors.white.withValues(alpha: 0.5)
                                      : theme.colorScheme.onSurface.withValues(
                                          alpha: 0.3,
                                        )),
                            boxShadow: hasActive
                                ? GlassTokens.glow(mint, intensity: 0.6)
                                : null,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs + 2),
                        Text(
                          l10n.roomDevicesSummary(
                            room.deviceCount,
                            room.activeCount,
                          ),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: image != null
                                ? Colors.white.withValues(alpha: 0.85)
                                : theme.colorScheme.onSurface.withValues(
                                    alpha: 0.65,
                                  ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${room.temperature}°',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: image != null
                                ? Colors.white.withValues(alpha: 0.75)
                                : theme.colorScheme.onSurface.withValues(
                                    alpha: 0.55,
                                  ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: image != null
                              ? Colors.white.withValues(alpha: 0.8)
                              : theme.colorScheme.onSurface.withValues(
                                  alpha: 0.4,
                                ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sheet "Tạo Phòng Mới": trả về (tên, biểu tượng) khi bấm Tạo phòng, null khi huỷ / chạm ra ngoài.
class _CreateRoomSheet extends StatefulWidget {
  const _CreateRoomSheet();

  @override
  State<_CreateRoomSheet> createState() => _CreateRoomSheetState();
}

class _CreateRoomSheetState extends State<_CreateRoomSheet> {
  static const _iconOptions = <(String, String, IconData)>[
    ('default', 'Mặc định', Icons.meeting_room_outlined),
    ('living', 'Phòng khách', Icons.weekend_outlined),
    ('bed', 'Phòng ngủ', Icons.bed_outlined),
    ('kitchen', 'Bếp', Icons.kitchen_outlined),
    ('bath', 'Phòng tắm', Icons.bathtub_outlined),
    ('garden', 'Sân vườn', Icons.nature_outlined),
  ];

  final _nameController = TextEditingController();
  String _selectedIcon = 'default';

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassBottomSheet(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: Icon(
                  Icons.create_new_folder_outlined,
                  color: theme.colorScheme.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.sm + 4),
              Expanded(
                child: Text(
                  'Tạo Phòng Mới',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _nameController,
            autofocus: true,
            maxLength: 100,
            decoration: glassInputDecoration(
              context,
              labelText: 'Tên phòng',
              hintText: 'VD: Phòng khách, Phòng làm việc...',
              prefixIcon: const Icon(Icons.meeting_room_rounded, size: 20),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Biểu tượng phòng',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: _iconOptions.map((opt) {
              return GlassFilterChip(
                label: opt.$2,
                icon: opt.$3,
                selected: _selectedIcon == opt.$1,
                onTap: () {
                  setState(() => _selectedIcon = opt.$1);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: theme.colorScheme.onSurface.withValues(
                      alpha: 0.72,
                    ),
                    side: BorderSide(
                      color: GlassTokens.borderSolid(theme.brightness),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Hủy'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm + 4),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                  ),
                  onPressed: () {
                    final name = _nameController.text.trim();
                    if (name.isEmpty) return;
                    Navigator.of(
                      context,
                    ).pop((name: name, icon: _selectedIcon));
                  },
                  child: const Text(
                    'Tạo phòng',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
