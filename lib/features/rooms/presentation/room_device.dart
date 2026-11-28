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
import '../../devices/data/device_providers.dart';
import '../../devices/domain/device.dart';
import '../../devices/presentation/device_visuals.dart';
import '../../devices/presentation/widgets/device_tile_card.dart';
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
                            ],
                          ),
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
