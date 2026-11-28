import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/localization/l10n_extensions.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/glass_tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/state_views.dart';
import '../../authentication/data/auth_providers.dart' show kUseMockData;
import '../../devices/data/device_providers.dart';
import '../../devices/domain/device.dart';
import '../../devices/presentation/device_visuals.dart';
import '../../devices/presentation/widgets/device_tile_card.dart';
import '../../home/data/home_providers.dart';
import '../data/room_providers.dart';

/// Nhóm filter map theo [DeviceType].
enum _DeviceFilter { all, lighting, electric, sensors, other }

extension _DeviceFilterX on _DeviceFilter {
  bool matches(DeviceType type) => switch (this) {
    _DeviceFilter.all => true,
    _DeviceFilter.lighting =>
      type == DeviceType.light || type == DeviceType.ledRgb,
    _DeviceFilter.electric =>
      type == DeviceType.thermostat ||
          type == DeviceType.fan ||
          type == DeviceType.speaker ||
          type == DeviceType.waterPump ||
          type == DeviceType.tv,
    _DeviceFilter.sensors =>
      type == DeviceType.sensor || type == DeviceType.camera,
    _DeviceFilter.other => type == DeviceType.lock,
  };
}

class RoomDeviceScreen extends ConsumerStatefulWidget {
  const RoomDeviceScreen({required this.roomId, super.key});

  final String roomId;

  @override
  ConsumerState<RoomDeviceScreen> createState() => _RoomDeviceScreenState();
}

class _RoomDeviceScreenState extends ConsumerState<RoomDeviceScreen> {
  _DeviceFilter _filter = _DeviceFilter.all;
  final _scrollController = ScrollController();
  bool _precached = false;
  bool _isSendingBatch = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      final rooms = ref.read(roomsProvider);
      final matched = rooms.where((r) => r.id == widget.roomId).firstOrNull;
      final key = matched?.name ?? matched?.slug ?? widget.roomId;
      final background = DeviceVisuals.roomCardImage(key);
      if (background != null) {
        precacheImage(AssetImage(background), context);
      }
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  String _filterLabel(_DeviceFilter filter) {
    final l10n = context.l10n;
    return switch (filter) {
      _DeviceFilter.all => l10n.filterAll,
      _DeviceFilter.lighting => l10n.filterLighting,
      _DeviceFilter.electric => l10n.filterElectric,
      _DeviceFilter.sensors => l10n.filterSensors,
      _DeviceFilter.other => l10n.filterOther,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final devicesAsync = ref.watch(devicesControllerProvider);
    final rooms = ref.watch(roomsProvider);
    final matchedRooms = rooms.where((r) => r.id == widget.roomId).toList();
    final roomName = matchedRooms.isEmpty
        ? widget.roomId
        : matchedRooms.first.name;
    // Ảnh phòng tra theo tên / slug phòng (id backend là UUID).
    final background = DeviceVisuals.roomCardImage(
      matchedRooms.isEmpty
          ? widget.roomId
          : (matchedRooms.first.name.isNotEmpty
                ? matchedRooms.first.name
                : matchedRooms.first.slug),
    );

    final allDevices = devicesAsync.valueOrNull ?? const <Device>[];
    final roomDevices = allDevices
        .where((d) => d.roomId == widget.roomId)
        .toList();
    final filtered = roomDevices.where((d) => _filter.matches(d.type)).toList();
    final activeCount = roomDevices.where((d) => d.isOn).length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final hPad = constraints.maxWidth >= AppSpacing.tabletBreakpoint
              ? 32.0
              : 20.0;
          final bannerHeight = constraints.maxWidth >= 900 ? 240.0 : 190.0;

          final backButton = GlassIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onTap: () => context.pop(),
          );

          // Nút trở về nổi cố định góc trên-trái: cuộn tới đâu cũng bấm được,
          // không phải lướt ngược lên đầu trang.
          return Stack(
            children: [
              CustomScrollView(
                controller: _scrollController,
                slivers: [
                  SliverSafeArea(
                    bottom: false,
                    sliver: SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        hPad,
                        AppSpacing.md,
                        hPad,
                        AppSpacing.navClearance,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate([
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Chừa chỗ cho nút trở về nổi (vẽ ở lớp trên).
                              const SizedBox.square(dimension: 44),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      roomName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.headlineLarge,
                                    ),
                                    Text(
                                      l10n.roomDevicesSummary(
                                        roomDevices.length,
                                        activeCount,
                                      ),
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: theme.colorScheme.onSurface
                                                .withValues(alpha: 0.55),
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              GlassIconButton(
                                icon: Icons.add_rounded,
                                tooltip: 'Thêm thiết bị',
                                onTap: () => context.push('/add-device'),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              GlassIconButton(
                                icon: Icons.more_horiz_rounded,
                                tooltip: 'Quản lý phòng',
                                onTap: () =>
                                    _showRoomOptionsSheet(context, roomName),
                              ),
                            ],
                          ),
                          if (roomDevices.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.md),
                            Opacity(
                              opacity: _isSendingBatch ? 0.55 : 1,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: GlassCard(
                                      onTap: _isSendingBatch
                                          ? null
                                          : () => _executeRoomBatch(true),
                                      radius: AppRadius.pill,
                                      blur: GlassTokens.blurSm,
                                      active: true,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.md,
                                        vertical: AppSpacing.sm + 2,
                                      ),
                                      borderGradient: LinearGradient(
                                        colors: [
                                          AppColors.auroraMintOnLight.withValues(
                                            alpha: 0.65,
                                          ),
                                          AppColors.auroraMintOnLight.withValues(
                                            alpha: 0.16,
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const Icon(
                                            Icons.power_rounded,
                                            size: 16,
                                            color: AppColors.auroraMintOnLight,
                                          ),
                                          const SizedBox(
                                            width: AppSpacing.xs + 2,
                                          ),
                                          Text(
                                            'Bật cả phòng',
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                  color:
                                                      AppColors.auroraMintOnLight,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: GlassCard(
                                      onTap: _isSendingBatch
                                          ? null
                                          : () => _executeRoomBatch(false),
                                      radius: AppRadius.pill,
                                      blur: GlassTokens.blurSm,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.md,
                                        vertical: AppSpacing.sm + 2,
                                      ),
                                      borderGradient: LinearGradient(
                                        colors: [
                                          AppColors.auroraWarning.withValues(
                                            alpha: 0.65,
                                          ),
                                          AppColors.auroraWarning.withValues(
                                            alpha: 0.16,
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const Icon(
                                            Icons.power_settings_new_rounded,
                                            size: 16,
                                            color: AppColors.auroraWarning,
                                          ),
                                          const SizedBox(
                                            width: AppSpacing.xs + 2,
                                          ),
                                          Text(
                                            'Tắt cả phòng',
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                  color:
                                                      AppColors.auroraWarning,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          if (background != null) ...[
                            _RoomBanner(
                              image: background,
                              height: bannerHeight,
                              activeCount: activeCount,
                              total: roomDevices.length,
                            ),
                            const SizedBox(height: AppSpacing.lg),
                          ],
                          SizedBox(
                            height: 46,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              clipBehavior: Clip.none,
                              itemCount: _DeviceFilter.values.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: AppSpacing.sm),
                              itemBuilder: (context, index) {
                                final filter = _DeviceFilter.values[index];
                                return GlassFilterChip(
                                  label: _filterLabel(filter),
                                  selected: _filter == filter,
                                  onTap: () => setState(() => _filter = filter),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          if (devicesAsync.isLoading && roomDevices.isEmpty)
                            const SizedBox(height: 320, child: LoadingView())
                          else if (filtered.isEmpty)
                            SizedBox(
                              height: 320,
                              child: EmptyView(
                                message: l10n.emptyTitle,
                                icon: Icons.devices_other_rounded,
                              ),
                            )
                          else
                            DeviceMasonryGrid(
                              devices: filtered,
                              onOpen: (device) => context.push(
                                '/rooms/${widget.roomId}/devices/${device.id}',
                              ),
                            ),
                        ]),
                      ),
                    ),
                  ),
                ],
              ),
              Positioned(
                left: hPad,
                top: MediaQuery.paddingOf(context).top + AppSpacing.md,
                child: backButton,
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _executeRoomBatch(bool turnOn) async {
    setState(() => _isSendingBatch = true);
    try {
      final action = turnOn ? 'TURN_ON' : 'TURN_OFF';
      final result = await ref
          .read(roomRepositoryProvider)
          .sendRoomCommand(roomId: widget.roomId, action: action);
      if (kUseMockData) {
        ref
            .read(devicesControllerProvider.notifier)
            .applyRoomPowerLocal(widget.roomId, turnOn);
      } else {
        await ref.read(devicesControllerProvider.notifier).refresh();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: result.isSuccess
                ? AppColors.auroraMintOnLight
                : AppColors.auroraWarning,
            content: Text(
              result.totalDevices == 0
                  ? 'Phòng chưa có thiết bị khả dụng.'
                  : '✓ ${result.successCount}/${result.totalDevices} thiết bị phản hồi',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.auroraError,
            content: Text('Không thể điều khiển phòng: $e'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSendingBatch = false);
      }
    }
  }

  ThemeData _roomDarkTheme(BuildContext context) {
    final theme = Theme.of(context);
    if (theme.brightness == Brightness.dark) {
      return theme;
    }
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.auroraAccent,
        brightness: Brightness.dark,
        primary: AppColors.auroraAccent,
      ),
      textTheme: theme.textTheme.apply(
        bodyColor: AppColors.onDark,
        displayColor: AppColors.onDark,
      ),
      splashFactory: NoSplash.splashFactory,
    );
  }

  void _showRoomOptionsSheet(BuildContext context, String currentName) {
    showModalBottomSheet<void>(
      useRootNavigator: true,
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Theme(
        data: _roomDarkTheme(ctx),
        child: GlassBottomSheet(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GlassOptionTile(
                icon: Icons.edit_rounded,
                color: AppColors.auroraMint,
                title: 'Đổi tên / Cập nhật phòng',
                subtitle: 'Đổi tên hiển thị của phòng "$currentName"',
                onTap: () {
                  Navigator.of(ctx).pop();
                  _showRenameRoomDialog(currentName);
                },
              ),
              Divider(
                height: 1,
                color: GlassTokens.borderSolid(Brightness.dark),
              ),
              GlassOptionTile(
                icon: Icons.delete_outline_rounded,
                color: AppColors.auroraError,
                titleColor: AppColors.auroraError,
                title: 'Xóa phòng (Safe Delete)',
                subtitle: 'Thiết bị bên trong vẫn được giữ lại',
                onTap: () {
                  Navigator.of(ctx).pop();
                  _confirmDeleteRoom(currentName);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showRenameRoomDialog(String currentName) async {
    final controller = TextEditingController(text: currentName);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => Theme(
        data: _roomDarkTheme(dialogCtx),
        child: GlassDialog(
          icon: Icons.edit_rounded,
          iconColor: AppColors.auroraMint,
          title: 'Cập nhật phòng',
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 100,
            style: const TextStyle(color: AppColors.onDark),
            decoration: glassInputDecoration(
              dialogCtx,
              labelText: 'Tên phòng mới',
              prefixIcon: const Icon(
                Icons.meeting_room_rounded,
                size: 20,
                color: AppColors.auroraAccent,
              ),
            ),
          ),
          actions: [
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                foregroundColor: AppColors.onDarkMuted,
                side: BorderSide(
                  color: GlassTokens.borderSolid(Brightness.dark),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
              ),
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                backgroundColor: AppColors.auroraAccent,
                foregroundColor: AppColors.auroraCanvasTop,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
              ),
              onPressed: () {
                if (controller.text.trim().isEmpty) {
                  return;
                }
                Navigator.of(dialogCtx).pop(true);
              },
              child: const Text(
                'Lưu',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
    final newName = controller.text.trim();
    controller.dispose();
    if (confirmed != true || newName.isEmpty) {
      return;
    }

    final homeId =
        ref.read(currentHomeIdProvider) ?? (kUseMockData ? 'mock-home-1' : '');
    if (homeId.isEmpty) {
      return;
    }

    try {
      await ref
          .read(roomRepositoryProvider)
          .updateRoom(homeId: homeId, roomId: widget.roomId, name: newName);
      ref.invalidate(roomsForHomeProvider(homeId));
      ref.invalidate(remoteRoomsProvider);
      ref.invalidate(roomsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.auroraMintOnLight,
            content: Text('Đã đổi tên phòng thành "$newName"'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.auroraError,
            content: Text('Không thể cập nhật phòng: $e'),
          ),
        );
      }
    }
  }

  Future<void> _confirmDeleteRoom(String currentName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => Theme(
        data: _roomDarkTheme(dialogCtx),
        child: GlassDialog(
          icon: Icons.delete_outline_rounded,
          iconColor: AppColors.auroraError,
          title: 'Xóa phòng an toàn?',
          content: Text(
            'Bạn có chắc muốn xóa phòng "$currentName"?\n\nCác thiết bị trong phòng sẽ không bị xóa mà được chuyển sang trạng thái chưa gán phòng.',
            style: Theme.of(dialogCtx).textTheme.bodyMedium?.copyWith(
              color: AppColors.onDarkMuted,
              height: 1.4,
            ),
          ),
          actions: [
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                foregroundColor: AppColors.onDarkMuted,
                side: BorderSide(
                  color: GlassTokens.borderSolid(Brightness.dark),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
              ),
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                backgroundColor: AppColors.auroraError,
                foregroundColor: AppColors.auroraCanvasTop,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
              ),
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: const Text(
                'Xóa phòng',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) {
      return;
    }

    final homeId =
        ref.read(currentHomeIdProvider) ?? (kUseMockData ? 'mock-home-1' : '');
    if (homeId.isEmpty) {
      return;
    }

    try {
      await ref
          .read(roomRepositoryProvider)
          .deleteRoom(homeId: homeId, roomId: widget.roomId);
      ref
          .read(devicesControllerProvider.notifier)
          .detachRoomFromDevices(widget.roomId);
      ref.invalidate(roomsForHomeProvider(homeId));
      ref.invalidate(remoteRoomsProvider);
      ref.invalidate(roomsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.auroraMintOnLight,
            content: Text('Đã xóa phòng "$currentName"'),
          ),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.auroraError,
            content: Text('Không thể xóa phòng: $e'),
          ),
        );
      }
    }
  }
}

/// Banner ảnh phòng bo góc lớn — giữ chất "ảnh nội thất" của thiết kế cũ
/// nhưng đặt trong thẻ sáng thay vì phủ toàn màn tối.
class _RoomBanner extends StatelessWidget {
  const _RoomBanner({
    required this.image,
    required this.height,
    required this.activeCount,
    required this.total,
  });

  final String image;
  final double height;
  final int activeCount;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.hero),
        boxShadow: GlassTokens.shadowSoft,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(image, fit: BoxFit.cover),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.4, 1],
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.45),
                ],
              ),
            ),
          ),
          Positioned(
            left: AppSpacing.lg,
            bottom: AppSpacing.lg,
            child: GlassContainer(
              radius: AppRadius.pill,
              blur: GlassTokens.blurMd,
              fill: Colors.white.withValues(alpha: 0.85),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: activeCount > 0
                          ? AppColors.primary
                          : AppColors.ink38,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$activeCount/$total đang bật',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
