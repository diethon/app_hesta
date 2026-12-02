import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
          type == DeviceType.tv ||
          type == DeviceType.computer,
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

  /// Lệnh cả phòng đang gửi: true = bật, false = tắt, null = không có.
  bool? _batchAction;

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
                          const SizedBox(height: AppSpacing.lg),
                          if (background != null) ...[
                            _RoomBanner(
                              image: background,
                              height: bannerHeight,
                              activeCount: activeCount,
                              total: roomDevices.length,
                              power: roomDevices.isEmpty
                                  ? null
                                  : _RoomPowerControl(
                                      activeCount: activeCount,
                                      total: roomDevices.length,
                                      busyAction: _batchAction,
                                      onChanged: _executeRoomBatch,
                                    ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                          ] else if (roomDevices.isNotEmpty) ...[
                            Align(
                              alignment: Alignment.centerRight,
                              child: _RoomPowerControl(
                                activeCount: activeCount,
                                total: roomDevices.length,
                                busyAction: _batchAction,
                                onChanged: _executeRoomBatch,
                                onImage: false,
                              ),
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
    if (_batchAction != null) return;
    setState(() => _batchAction = turnOn);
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
        setState(() => _batchAction = null);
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
    this.power,
  });

  final String image;
  final double height;
  final int activeCount;
  final int total;

  /// Nút bật / tắt cả phòng, đặt ở góc phải dưới của ảnh.
  final Widget? power;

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
          if (power != null)
            Positioned(
              right: AppSpacing.md,
              bottom: AppSpacing.md,
              child: power!,
            ),
        ],
      ),
    );
  }
}

/// Công tắc cả phòng dạng viên kính mờ 2 nửa (Bật | Tắt) nằm trên ảnh phòng.
/// Nửa đang đúng trạng thái phòng (tất cả bật / tất cả tắt) được tô sáng; nửa vừa bấm
/// hiện vòng quay nhỏ trong lúc chờ thiết bị phản hồi.
class _RoomPowerControl extends StatelessWidget {
  const _RoomPowerControl({
    required this.activeCount,
    required this.total,
    required this.busyAction,
    required this.onChanged,
    this.onImage = true,
  });

  final int activeCount;
  final int total;
  final bool? busyAction;
  final ValueChanged<bool> onChanged;

  /// true: nằm trên ảnh (kính tối, chữ trắng); false: nằm trên nền trang.
  final bool onImage;

  @override
  Widget build(BuildContext context) {
    final allOn = total > 0 && activeCount == total;
    final allOff = activeCount == 0;
    final busy = busyAction != null;
    final fg = onImage ? Colors.white : AppColors.ink;
    return Semantics(
      container: true,
      label: 'Điều khiển cả phòng',
      child: GlassContainer(
        radius: AppRadius.pill,
        blur: GlassTokens.blurMd,
        fill: onImage
            ? Colors.black.withValues(alpha: 0.32)
            : Colors.white.withValues(alpha: 0.7),
        padding: const EdgeInsets.all(4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _RoomPowerHalf(
              icon: Icons.lightbulb_rounded,
              label: 'Bật hết',
              selected: allOn,
              busy: busyAction == true,
              enabled: !busy,
              foreground: fg,
              accent: AppColors.lightGlow,
              onTap: () => onChanged(true),
            ),
            Container(
              width: 1,
              height: 18,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              color: fg.withValues(alpha: 0.22),
            ),
            _RoomPowerHalf(
              icon: Icons.power_settings_new_rounded,
              label: 'Tắt hết',
              selected: allOff,
              busy: busyAction == false,
              enabled: !busy,
              foreground: fg,
              accent: fg,
              onTap: () => onChanged(false),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoomPowerHalf extends StatelessWidget {
  const _RoomPowerHalf({
    required this.icon,
    required this.label,
    required this.selected,
    required this.busy,
    required this.enabled,
    required this.foreground,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool busy;
  final bool enabled;
  final Color foreground;
  final Color accent;
  final VoidCallback onTap;

  static const _duration = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Nửa đang chọn: nền trắng, chữ mực; nửa còn lại: trong suốt trên kính.
    final textColor = selected ? AppColors.ink : foreground;
    final iconColor = selected
        ? (accent == foreground ? AppColors.ink : accent)
        : foreground.withValues(alpha: 0.9);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: AnimatedOpacity(
        duration: _duration,
        opacity: enabled || busy ? 1 : 0.5,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled
                ? () {
                    HapticFeedback.lightImpact();
                    onTap();
                  }
                : null,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: AnimatedContainer(
              duration: _duration,
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: selected
                    ? Colors.white.withValues(alpha: 0.94)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : const [],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 16,
                    child: busy
                        ? CircularProgressIndicator(
                            strokeWidth: 2,
                            color: textColor,
                          )
                        : Icon(icon, size: 16, color: iconColor),
                  ),
                  const SizedBox(width: 6),
                  AnimatedDefaultTextStyle(
                    duration: _duration,
                    style: (theme.textTheme.labelMedium ?? const TextStyle())
                        .copyWith(
                          color: textColor,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.1,
                        ),
                    child: Text(label),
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
