import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/localization/l10n_extensions.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/glass_tokens.dart';
import '../../../core/services/backend_resolver.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/state_views.dart';
import '../../authentication/presentation/auth_controller.dart';
import '../../devices/data/device_providers.dart';
import '../../devices/domain/device.dart';
import '../../devices/presentation/widgets/device_tile_card.dart';
import '../../groups/presentation/device_group_strip.dart';
import '../../rooms/data/room_providers.dart';
import '../../scene/data/scene_providers.dart';
import '../../scene/domain/scene.dart';
import '../../scene/presentation/scene_icons.dart';
import '../../recommendation/presentation/widgets/top_recommendation_banner.dart';
import '../../voice/presentation/voice_assistant_sheet.dart';
import 'widgets/hero_house_model.dart';
import 'widgets/home_energy_card.dart';

/// Bộ lọc thiết bị trên Home: yêu thích / tất cả / theo phòng.
const _filterFavorites = '__favorites';
const _filterAll = '__all';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String _filter = _filterFavorites;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final devices = ref.watch(devicesControllerProvider);
    final mode = ref.watch(connectionModeControllerProvider);
    final session = ref.watch(authControllerProvider).session;
    final rooms = ref.watch(roomsProvider);
    final date = DateFormat(
      'EEEE, d MMMM',
      l10n.localeName,
    ).format(DateTime.now());

    final items = devices.valueOrNull ?? const <Device>[];
    final sensor = items.cast<Device?>().firstWhere(
      (d) => d?.rawType?.toUpperCase() == 'TEMP_HUMID_SENSOR',
      orElse: () => items.cast<Device?>().firstWhere(
        (d) =>
            d?.type == DeviceType.sensor &&
            (d?.temperature != null || d?.humidity != null),
        orElse: () => null,
      ),
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 900;
          final hPad = constraints.maxWidth >= AppSpacing.tabletBreakpoint
              ? 32.0
              : 20.0;

          final header = _Header(
            date: date,
            name: session?.name ?? 'Alex',
            mode: mode,
          );

          final chips = _RoomChips(
            selected: _filter,
            rooms: [for (final r in rooms) (r.id, r.name)],
            onSelected: (value) => setState(() => _filter = value),
          );

          final deviceSection = devices.when(
            data: (list) => _DeviceSection(devices: list, filter: _filter),
            loading: () => const SizedBox(height: 420, child: LoadingView()),
            error: (error, _) => SizedBox(
              height: 420,
              child: ErrorView(
                message: error.toString(),
                onRetry: () =>
                    ref.read(devicesControllerProvider.notifier).load(),
              ),
            ),
          );

          final sidePanel = _SidePanel(
            devices: items,
            stacked: !isWide,
            temperature: sensor?.temperature,
            humidity: sensor?.humidity,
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
                        // Có gợi ý thì đứng đầu trang, đẩy phần còn lại xuống;
                        // không có thì tự ẩn, bố cục giữ nguyên.
                        const TopRecommendationBanner(),
                        header,
                        const SizedBox(height: AppSpacing.lg),
                        chips,
                        const SizedBox(height: AppSpacing.lg),
                        if (isWide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    deviceSection,
                                    const SizedBox(height: AppSpacing.lg),
                                    const HomeEnergyCard(),
                                  ],
                                ),
                              ),
                              const SizedBox(width: AppSpacing.lg),
                              SizedBox(width: 360, child: sidePanel),
                            ],
                          )
                        else ...[
                          if (items.isNotEmpty) ...[
                            _HomeHeroCard(
                              devices: items,
                              compact: false,
                              temperature: sensor?.temperature,
                              humidity: sensor?.humidity,
                            ),
                            const SizedBox(height: AppSpacing.lg),
                          ],
                          deviceSection,
                          const SizedBox(height: AppSpacing.lg),
                          const HomeEnergyCard(),
                          const SizedBox(height: AppSpacing.lg),
                          sidePanel,
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Header: ngày + lời chào lớn nét mảnh, nút nhanh, avatar
// ─────────────────────────────────────────────────────────────────────
class _Header extends StatelessWidget {
  const _Header({required this.date, required this.name, required this.mode});

  final String date;
  final String name;
  final ConnectionMode mode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.5);

    final greeting = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                _capitalize(date),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(color: muted),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            _ConnectionDot(mode: mode),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          // Same 12h / 18h split as the web dashboard.
          switch (DateTime.now().hour) {
            < 12 => l10n.goodMorning(name),
            < 18 => l10n.goodAfternoon(name),
            _ => l10n.goodEvening(name),
          },
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.displaySmall,
        ),
      ],
    );

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Trợ lý giọng nói (voice-service), giống nút micro trên web.
        const VoiceAssistantButton(),
        const SizedBox(width: AppSpacing.sm),
        GlassIconButton(
          icon: Icons.add_rounded,
          tooltip: 'Thêm thiết bị',
          size: 48,
          onTap: () => context.push('/add-device'),
        ),
        const SizedBox(width: AppSpacing.sm),
        GlassIconButton(
          icon: Icons.notifications_none_rounded,
          tooltip: l10n.notifications,
          size: 48,
          onTap: () => context.go('/profile/notifications'),
        ),
        const SizedBox(width: AppSpacing.sm),
        _Avatar(name: name, onTap: () => context.go('/profile')),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 620) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Align(alignment: Alignment.centerRight, child: actions),
              const SizedBox(height: AppSpacing.md),
              greeting,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: greeting),
            const SizedBox(width: AppSpacing.md),
            actions,
          ],
        );
      },
    );
  }

  static String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

class _ConnectionDot extends StatelessWidget {
  const _ConnectionDot({required this.mode});

  final ConnectionMode mode;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final (label, color) = switch (mode) {
      ConnectionMode.edge => (l10n.localMode, AppColors.auroraMintOnLight),
      ConnectionMode.cloud => (l10n.cloudMode, AppColors.auroraMintOnLight),
      ConnectionMode.offline => (l10n.offline, AppColors.error),
    };
    return Flexible(
      child: Tooltip(
        message: label,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.onTap});

  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return Semantics(
      button: true,
      label: name,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF5A5A63), AppColors.primary],
            ),
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: GlassTokens.shadowSoft,
          ),
          alignment: Alignment.center,
          child: Text(
            initial,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: Colors.white),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Chip lọc phòng (Yêu thích / Tất cả / từng phòng)
// ─────────────────────────────────────────────────────────────────────
class _RoomChips extends StatelessWidget {
  const _RoomChips({
    required this.selected,
    required this.rooms,
    required this.onSelected,
  });

  final String selected;
  final List<(String, String)> rooms;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final entries = <(String, String, IconData?)>[
      (_filterFavorites, l10n.favoriteDevices, Icons.star_rounded),
      (_filterAll, l10n.filterAll, null),
      for (final room in rooms) (room.$1, room.$2, null),
    ];

    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: entries.length,
        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
        itemBuilder: (context, index) {
          final entry = entries[index];
          return GlassFilterChip(
            label: entry.$2,
            icon: entry.$3,
            selected: selected == entry.$1,
            onTap: () => onSelected(entry.$1),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Lưới thiết bị bento
// ─────────────────────────────────────────────────────────────────────
class _DeviceSection extends StatelessWidget {
  const _DeviceSection({required this.devices, required this.filter});

  final List<Device> devices;
  final String filter;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final shown = switch (filter) {
      _filterFavorites => devices.where((d) => d.isFavorite).toList(),
      _filterAll => devices,
      _ => devices.where((d) => d.roomId == filter).toList(),
    };
    final active = shown.where((d) => d.isOn).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              filter == _filterFavorites ? l10n.favoriteDevices : 'Thiết bị',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              '$active/${shown.length}',
              style: theme.textTheme.titleLarge?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
                fontWeight: FontWeight.w400,
              ),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: () => context.go('/rooms'),
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: Text(l10n.viewAll),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (shown.isEmpty)
          GlassContainer(
            radius: AppRadius.card,
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: EmptyView(message: l10n.emptyTitle),
          )
        else
          DeviceMasonryGrid(
            devices: shown,
            onOpen: (device) => context.go('/home/devices/${device.id}'),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Cột phụ (tablet) / phần dưới (điện thoại)
// ─────────────────────────────────────────────────────────────────────
class _SidePanel extends StatelessWidget {
  const _SidePanel({
    required this.devices,
    required this.stacked,
    this.temperature,
    this.humidity,
  });

  final List<Device> devices;
  final int? temperature;
  final int? humidity;

  /// true → hiển thị dưới lưới thiết bị (đã có hero card ở trên).
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tv = devices.where((d) => d.type == DeviceType.tv).firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!stacked && devices.isNotEmpty) ...[
          _HomeHeroCard(
            devices: devices,
            compact: true,
            temperature: temperature,
            humidity: humidity,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (devices.isNotEmpty) ...[
          _StatusPillsRow(devices: devices),
          const SizedBox(height: AppSpacing.lg),
        ],

        _RemoteShortcut(tv: tv),
        const SizedBox(height: AppSpacing.lg),
        _SectionLabel(label: l10n.quickAccess),
        const SizedBox(height: AppSpacing.md),
        const _QuickAccessGrid(),
        const SizedBox(height: AppSpacing.lg),
        _SectionLabel(label: l10n.quickScenes),
        const SizedBox(height: AppSpacing.md),
        const _QuickScenes(),
        const SizedBox(height: AppSpacing.lg),
        const DeviceGroupStrip(),
        _SectionLabel(label: l10n.recentActivity),
        const SizedBox(height: AppSpacing.md),
        const _ActivityList(),
      ],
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
    final tiles = [
      GlassIconTile(
        icon: Icons.auto_awesome_rounded,
        label: l10n.automations,
        subtitle: l10n.automationsSubtitle,
        onTap: () => context.push('/automation'),
      ),
      GlassIconTile(
        icon: Icons.psychology_rounded,
        label: 'Gợi ý AI',
        subtitle: 'Phân tích thói quen',
        color: AppColors.orbViolet,
        onTap: () => context.go('/automation?tab=recommendations'),
      ),
      GlassIconTile(
        icon: Icons.layers_rounded,
        label: 'Kịch bản',
        subtitle: 'Kịch bản thiết bị',
        color: AppColors.orbAzure,
        onTap: () => context.push('/scenes'),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth > 560 ? 4 : 2;
        final w = (constraints.maxWidth - AppSpacing.md * (cols - 1)) / cols;
        return Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: [for (final t in tiles) SizedBox(width: w, child: t)],
        );
      },
    );
  }
}

/// Thẻ mực đen nổi bật mở giao diện Remote TV.
class _RemoteShortcut extends StatelessWidget {
  const _RemoteShortcut({required this.tv});

  final Device? tv;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tv = this.tv;

    return GlassCard(
      onTap: () {
        if (tv == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Chưa có TV nào trong nhà — hãy thêm thiết bị TV.'),
            ),
          );
          return;
        }
        context.push('/remote/${tv.id}');
      },
      fill: AppColors.ink,
      borderGradient: const LinearGradient(
        colors: [Color(0x33FFFFFF), Color(0x05FFFFFF)],
      ),
      shadows: GlassTokens.glow(Colors.black, intensity: 0.8),
      padding: const EdgeInsets.all(AppSpacing.md),
      semanticLabel: 'Remote TV',
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(
                alpha: (tv?.isOn ?? false) ? 0.3 : 0.1,
              ),
            ),
            child: const Icon(
              Icons.settings_remote_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Điều khiển TV',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  tv == null
                      ? 'Chưa kết nối TV'
                      : '${tv.name} • ${tv.isOn ? 'Đang bật' : 'Đang tắt'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
            ),
            child: const Icon(
              Icons.arrow_forward_rounded,
              color: AppColors.ink,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Hero card: trạng thái an ninh + khí hậu trong nhà + mô hình 3D ngôi nhà
// ─────────────────────────────────────────────────────────────────────
class _HomeHeroCard extends StatelessWidget {
  const _HomeHeroCard({
    required this.devices,
    required this.compact,
    this.temperature,
    this.humidity,
  });
  final List<Device> devices;

  /// Từ cảm biến nhiệt-ẩm; null → ẩn chỉ số tương ứng.
  final int? temperature;
  final int? humidity;

  /// compact = cột phụ tablet (xếp dọc: chữ trên, mô hình dưới).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    const mint = AppColors.auroraMintOnLight;

    final locks = devices.where((d) => d.type == DeviceType.lock);
    final allSecured = locks.isNotEmpty && locks.every((d) => d.isOn);
    final hasClimate = temperature != null || humidity != null;

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: (allSecured ? mint : AppColors.warning).withValues(
              alpha: 0.12,
            ),
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                allSecured
                    ? Icons.verified_user_rounded
                    : Icons.gpp_maybe_rounded,
                color: allSecured ? mint : AppColors.warning,
                size: 16,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  allSecured ? 'Cửa đã khoá' : 'Có cửa đang mở',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: allSecured ? mint : AppColors.warning,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        // Tiêu đề + khí hậu trong nhà nằm cùng hàng, bên phải tiêu đề.
        Row(
          children: [
            Flexible(
              child: Text(
                allSecured ? l10n.homeSecure : l10n.homeAttention,
                style: theme.textTheme.headlineLarge,
              ),
            ),
            if (hasClimate) ...[
              const SizedBox(width: AppSpacing.md),
              _ClimateReadout(temperature: temperature, humidity: humidity),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          allSecured ? l10n.homeSecureSubtitle : l10n.homeAttentionSubtitle,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
          ),
        ),
      ],
    );

    return GlassContainer(
      radius: AppRadius.hero,
      blur: GlassTokens.blurLg,
      active: true,
      shadows: GlassTokens.shadowSoft,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                info,
                const SizedBox(height: 200, child: HeroHouseModel()),
              ],
            )
          : SizedBox(
              height: 200,
              child: Row(
                children: [
                  Expanded(
                    flex: hasClimate ? 3 : 5,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      // Rộng hơn khi có nhiệt độ/độ ẩm cạnh tiêu đề.
                      child: SizedBox(
                        width: hasClimate ? 270 : 220,
                        child: info,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: hasClimate ? 2 : 4,
                    child: const HeroHouseModel(),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Khí hậu trong nhà, đặt bên phải tiêu đề hero: hai dòng xếp dọc
/// (nhiệt độ trên, độ ẩm dưới), ngăn với tiêu đề bởi một vạch mảnh.
class _ClimateReadout extends StatelessWidget {
  const _ClimateReadout({this.temperature, this.humidity});

  final int? temperature;
  final int? humidity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stats = <Widget>[
      if (temperature != null)
        _ClimateStat(
          icon: Icons.thermostat_rounded,
          tint: AppColors.lightGlow,
          value: '$temperature',
          unit: '°C',
          label: 'Nhiệt độ',
        ),
      if (humidity != null)
        _ClimateStat(
          icon: Icons.water_drop_rounded,
          tint: AppColors.orbAzure,
          value: '$humidity',
          unit: '%',
          label: 'Độ ẩm',
        ),
    ];

    return IntrinsicHeight(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          VerticalDivider(
            width: 1,
            thickness: 1,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.1),
          ),
          const SizedBox(width: AppSpacing.md),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < stats.length; i++) ...[
                if (i > 0) const SizedBox(height: 6),
                stats[i],
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ClimateStat extends StatelessWidget {
  const _ClimateStat({
    required this.icon,
    required this.tint,
    required this.value,
    required this.unit,
    required this.label,
  });

  final IconData icon;
  final Color tint;
  final String value;
  final String unit;

  /// Chỉ dùng cho trình đọc màn hình — biểu tượng đã đủ nghĩa khi nhìn.
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.5);

    return Semantics(
      label: '$label $value$unit',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: tint.withValues(alpha: 0.16),
            ),
            child: Icon(icon, size: 13, color: tint),
          ),
          const SizedBox(width: 6),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    height: 1.1,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                TextSpan(
                  text: unit,
                  style: theme.textTheme.labelSmall?.copyWith(color: muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Pill số liệu thật
// ─────────────────────────────────────────────────────────────────────
class _StatusPillsRow extends StatelessWidget {
  const _StatusPillsRow({required this.devices});
  final List<Device> devices;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    const mint = AppColors.auroraMintOnLight;

    final locks = devices.where((d) => d.type == DeviceType.lock).toList();
    final openLocks = locks.where((d) => !d.isOn).length;
    final lights = devices.where((d) => d.type == DeviceType.light).toList();
    final lightsOn = lights.where((d) => d.isOn).length;
    final cameras = devices.where((d) => d.type == DeviceType.camera);
    final armed = cameras.isNotEmpty && cameras.every((d) => d.isOn);

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        GlassStatusPill(
          icon: Icons.door_front_door_outlined,
          value: '$openLocks/${locks.length}',
          label: l10n.doorsOpen,
          color: openLocks == 0 ? mint : AppColors.warning,
          onTap: () => context.go('/rooms'),
        ),
        GlassStatusPill(
          icon: Icons.lightbulb_outline_rounded,
          value: '$lightsOn/${lights.length}',
          label: l10n.lightsOn,
          color: AppColors.primary,
          onTap: () => context.go('/rooms'),
        ),
        GlassStatusPill(
          icon: Icons.shield_outlined,
          label: armed ? l10n.systemArmed : l10n.systemDisarmed,
          color: armed ? mint : AppColors.warning,
          onTap: () => context.go('/camera'),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Quick Scenes
// ─────────────────────────────────────────────────────────────────────
class _QuickScenes extends ConsumerStatefulWidget {
  const _QuickScenes();

  @override
  ConsumerState<_QuickScenes> createState() => _QuickScenesState();
}

class _QuickScenesState extends ConsumerState<_QuickScenes> {
  String? _executingSceneId;

  Future<void> _executeScene(Scene scene) async {
    setState(() => _executingSceneId = scene.id);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final error = await ref
        .read(scenesListProvider.notifier)
        .executeScene(scene.id);

    if (mounted) {
      setState(() => _executingSceneId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error ?? 'Đã kích hoạt kịch bản: ${scene.name}'),
          backgroundColor: error == null
              ? (isDark ? AppColors.auroraMint : AppColors.auroraMintOnLight)
              : AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scenesAsync = ref.watch(scenesListProvider);

    return scenesAsync.when(
      data: (scenes) {
        final enabledScenes = scenes.where((s) => s.enabled).toList();

        return SizedBox(
          height: 104,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: enabledScenes.length + 1,
            separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.md),
            itemBuilder: (context, index) {
              if (index == enabledScenes.length) {
                return _AddSceneButton(
                  onTap: () => context.go('/scenes'),
                  label: l10n.sceneAdd,
                );
              }
              final scene = enabledScenes[index];
              return _SceneButton(
                icon: SceneIcons.getIcon(scene.icon),
                label: scene.name,
                isExecuting: _executingSceneId == scene.id,
                onTap: () => _executeScene(scene),
              );
            },
          ),
        );
      },
      loading: () => const SizedBox(
        height: 104,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => SizedBox(
        height: 104,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            _AddSceneButton(
              onTap: () => context.go('/scenes'),
              label: 'Mở Kịch bản',
            ),
          ],
        ),
      ),
    );
  }
}

class _SceneButton extends StatelessWidget {
  const _SceneButton({
    required this.icon,
    required this.label,
    required this.isExecuting,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isExecuting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;

    return Column(
      children: [
        GlassCard(
          onTap: isExecuting ? null : onTap,
          radius: AppRadius.lg + 2,
          padding: EdgeInsets.zero,
          semanticLabel: label,
          child: SizedBox.square(
            dimension: 64,
            child: isExecuting
                ? Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: accent,
                      ),
                    ),
                  )
                : Icon(
                    icon,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
                    size: 26,
                  ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          width: 72,
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
            ),
          ),
        ),
      ],
    );
  }
}

class _AddSceneButton extends StatelessWidget {
  const _AddSceneButton({required this.onTap, required this.label});

  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        GlassCard(
          onTap: onTap,
          radius: AppRadius.lg + 2,
          padding: EdgeInsets.zero,
          semanticLabel: label,
          child: SizedBox.square(
            dimension: 64,
            child: Icon(
              Icons.add_rounded,
              color: theme.colorScheme.primary,
              size: 28,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          width: 72,
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Recent Activity
// ─────────────────────────────────────────────────────────────────────
class _ActivityList extends StatelessWidget {
  const _ActivityList();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final activities = [
      (Icons.person_rounded, l10n.activityArrived, '08:30'),
      (Icons.light_mode_rounded, l10n.activityMorningRoutine, '07:00'),
      (Icons.security_rounded, l10n.activityPatioMotion, '03:12'),
    ];

    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: [
          for (final (index, activity) in activities.indexed) ...[
            if (index > 0)
              Divider(
                height: AppSpacing.md,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
              ),
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
                  ),
                  child: Icon(
                    activity.$1,
                    size: 18,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(activity.$2, style: theme.textTheme.labelMedium),
                ),
                Text(
                  activity.$3,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
