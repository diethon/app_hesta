import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/localization/l10n_extensions.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/dashboard_theme.dart';
import '../../../app/theme/glass_tokens.dart';
import '../../authentication/presentation/auth_controller.dart';
import '../../devices/domain/device.dart';
import '../../devices/presentation/dashboard_devices_screen.dart';
import '../../home/data/home_providers.dart';
import '../../notifications/data/notification_providers.dart';
import '../data/energy_providers.dart';
import '../data/models/energy_models.dart';
import '../domain/evn_tier_calculator.dart';

enum _EnergyTab { overview, protection }

final _monthlyUsageProvider = FutureProvider.autoDispose<double>((ref) async {
  final homeId = ref.watch(currentHomeIdProvider);
  final repository = ref.watch(energyRepositoryProvider);
  final analytics = await repository.getHomeEnergyAnalytics(homeId: homeId);
  return analytics.summary.totalKwh;
});

class EnergyScreen extends ConsumerStatefulWidget {
  const EnergyScreen({super.key});

  @override
  ConsumerState<EnergyScreen> createState() => _EnergyScreenState();
}

class _EnergyScreenState extends ConsumerState<EnergyScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _barAnimCtrl;
  late final Animation<double> _barAnim;
  _EnergyTab _tab = _EnergyTab.overview;
  bool _openedProtection = false;

  @override
  void initState() {
    super.initState();
    _barAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _barAnim = CurvedAnimation(parent: _barAnimCtrl, curve: GlassTokens.curve);
    _barAnimCtrl.forward();
  }

  @override
  void dispose() {
    _barAnimCtrl.dispose();
    super.dispose();
  }

  void _restartChart() {
    _barAnimCtrl.forward(from: 0);
  }

  Future<void> _showDevices() async {
    final device = await Navigator.of(context, rootNavigator: true)
        .push<Device>(
          MaterialPageRoute(builder: (_) => const DashboardDevicesScreen()),
        );
    if (device != null && mounted) {
      await context.push('/home/devices/${Uri.encodeComponent(device.id)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final selectedPeriod = ref.watch(selectedEnergyPeriodProvider);
    final analyticsAsync = ref.watch(energyAnalyticsProvider);
    final isOverview = _tab == _EnergyTab.overview;
    final monthlyUsage = selectedPeriod == '30D'
        ? analyticsAsync.whenData((data) => data.summary.totalKwh)
        : ref.watch(_monthlyUsageProvider);
    final homeId = ref.watch(currentHomeIdProvider);
    final unreadCount =
        ref
            .watch(notificationsControllerProvider)
            .valueOrNull
            ?.where((n) => !n.read)
            .length ??
        0;
    final session = ref.watch(authControllerProvider).session;
    final givenName = (session?.name ?? '').trim().split(RegExp(r'\s+')).last;
    final avatarInitial = givenName.isNotEmpty
        ? givenName.characters.first.toUpperCase()
        : 'H';

    void refresh() {
      if (isOverview) {
        ref.invalidate(energyAnalyticsProvider);
        if (selectedPeriod != '30D') ref.invalidate(_monthlyUsageProvider);
        _restartChart();
      } else {
        ref.invalidate(demandResponseSettingsProvider);
      }
    }

    return DashboardTheme(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: CustomScrollView(
          slivers: [
            SliverAppBar(
              elevation: 0,
              scrolledUnderElevation: 0,
              backgroundColor: Colors.transparent,
              systemOverlayStyle: SystemUiOverlayStyle.dark,
              surfaceTintColor: Colors.transparent,
              automaticallyImplyLeading: false,
              centerTitle: false,
              toolbarHeight: 64,
              title: Text(
                'Tiêu thụ điện năng',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: DashboardPalette.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
              foregroundColor: DashboardPalette.ink,
              actions: [
                IconButton(
                  icon: Badge(
                    isLabelVisible: unreadCount > 0,
                    label: Text(
                      unreadCount > 99 ? '99+' : '$unreadCount',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Icon(Icons.notifications_outlined),
                  ),
                  tooltip: l10n.notifications,
                  onPressed: () => context.go('/profile/notifications'),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 4, right: AppSpacing.md),
                  child: Semantics(
                    button: true,
                    label: l10n.profile,
                    child: InkResponse(
                      onTap: () => context.go('/profile'),
                      radius: 24,
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Center(
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  DashboardPalette.accent,
                                  DashboardPalette.highlight,
                                ],
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              avatarInitial,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.navClearance,
              ),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _EnergyToolbar(
                      tab: _tab,
                      period: selectedPeriod,
                      onTabChanged: (tab) => setState(() {
                        _tab = tab;
                        if (tab == _EnergyTab.protection) {
                          _openedProtection = true;
                        }
                      }),
                      onPeriodChanged: (period) {
                        ref.read(selectedEnergyPeriodProvider.notifier).state =
                            period;
                        _restartChart();
                      },
                      onRefresh: isOverview && analyticsAsync.isLoading
                          ? null
                          : refresh,
                      onOpenDevices: _showDevices,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Visibility(
                      visible: isOverview,
                      maintainState: true,
                      child: analyticsAsync.when(
                        loading: () => const _LoadingEnergySection(),
                        error: (err, _) => _ErrorEnergySection(
                          error: err.toString(),
                          onRetry: refresh,
                        ),
                        data: (data) => _EnergyDataSection(
                          key: ValueKey(homeId),
                          data: data,
                          monthlyUsage: monthlyUsage,
                          barAnim: _barAnim,
                        ),
                      ),
                    ),
                    if (_openedProtection)
                      Visibility(
                        key: const ValueKey(_EnergyTab.protection),
                        visible: !isOverview,
                        maintainState: true,
                        child: _DemandResponseSection(key: ValueKey(homeId)),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EnergyToolbar extends StatelessWidget {
  const _EnergyToolbar({
    required this.tab,
    required this.period,
    required this.onTabChanged,
    required this.onPeriodChanged,
    required this.onRefresh,
    required this.onOpenDevices,
  });

  final _EnergyTab tab;
  final String period;
  final ValueChanged<_EnergyTab> onTabChanged;
  final ValueChanged<String> onPeriodChanged;
  final VoidCallback? onRefresh;
  final VoidCallback onOpenDevices;

  @override
  Widget build(BuildContext context) {
    final style = SegmentedButton.styleFrom(
      backgroundColor: DashboardPalette.surface,
      foregroundColor: DashboardPalette.muted,
      selectedBackgroundColor: DashboardPalette.accent,
      selectedForegroundColor: Colors.white,
      side: const BorderSide(color: DashboardPalette.border),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
    );
    final tabs = SegmentedButton<_EnergyTab>(
      style: style,
      expandedInsets: EdgeInsets.zero,
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(
          value: _EnergyTab.overview,
          label: Text('Tổng quan & Hóa đơn', textAlign: TextAlign.center),
        ),
        ButtonSegment(
          value: _EnergyTab.protection,
          label: Text('Bảo vệ quá tải', textAlign: TextAlign.center),
        ),
      ],
      selected: {tab},
      onSelectionChanged: (selection) => onTabChanged(selection.single),
    );
    Widget tools(WrapAlignment alignment) => Wrap(
      alignment: alignment,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        if (tab == _EnergyTab.overview)
          SegmentedButton<String>(
            style: style,
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: '24H', label: Text('24 Giờ')),
              ButtonSegment(value: '7D', label: Text('7 Ngày')),
              ButtonSegment(value: '30D', label: Text('Tháng Này')),
            ],
            selected: {period},
            onSelectionChanged: (selection) =>
                onPeriodChanged(selection.single),
          ),
        OutlinedButton.icon(
          onPressed: onRefresh,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Làm mới'),
        ),
        OutlinedButton.icon(
          onPressed: onOpenDevices,
          icon: const Icon(Icons.devices_other_outlined),
          label: const Text('Thiết bị'),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 840) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SizedBox(width: 320, child: tabs),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: tools(WrapAlignment.end)),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            tabs,
            const SizedBox(height: AppSpacing.sm),
            tools(WrapAlignment.start),
          ],
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Main Data View
// ─────────────────────────────────────────────────────────────────────
class _EnergyDataSection extends StatelessWidget {
  const _EnergyDataSection({
    required this.data,
    required this.monthlyUsage,
    required this.barAnim,
    super.key,
  });

  final EnergyAnalyticsModel data;
  final AsyncValue<double> monthlyUsage;
  final Animation<double> barAnim;

  @override
  Widget build(BuildContext context) {
    final summary = data.summary;

    final comparisonPercent = summary.comparisonLastPeriodPercent;
    final isReduced = comparisonPercent <= 0;
    final points = data.timeSeries;
    final peak = points.isEmpty
        ? null
        : points.reduce((a, b) => a.kwh >= b.kwh ? a : b);
    final average = points.isEmpty
        ? null
        : points.fold<double>(0, (sum, point) => sum + point.kwh) /
              points.length;
    final cards = [
      _KpiCard(
        icon: Icons.bolt_rounded,
        iconColor: DashboardPalette.warning,
        label: 'Điện năng tiêu thụ',
        value: formatKwh(summary.totalKwh),
        unit: 'kWh',
        detail:
            'Hoạt động: ${summary.activeDeviceCount}/${summary.totalDeviceCount}',
        badgeText: comparisonPercent != 0
            ? '${isReduced ? '' : '+'}${comparisonPercent.toStringAsFixed(1)}%'
            : null,
        badgeColor: isReduced
            ? DashboardPalette.positive
            : DashboardPalette.error,
      ),
      _KpiCard(
        icon: Icons.payments_outlined,
        iconColor: DashboardPalette.positive,
        label: 'Tiền điện tạm tính',
        value: formatVnd(summary.estimatedCostVnd),
        detail: 'Đã gồm VAT 8%',
        badgeText: 'Bậc ${summary.currentTier}',
      ),
      _KpiCard(
        icon: Icons.trending_up_rounded,
        iconColor: DashboardPalette.accent,
        label: 'Dự báo cuối tháng',
        value: formatKwh(summary.projectedMonthKwh),
        unit: 'kWh',
        detail: 'Ước tính: ${formatVnd(summary.projectedMonthCostVnd)}',
      ),
      _KpiCard(
        icon: Icons.show_chart_rounded,
        iconColor: DashboardPalette.highlightText,
        label: 'Trung bình & đỉnh mốc',
        value: average == null ? '—' : formatKwh(average),
        unit: 'kWh/mốc',
        detail: peak == null
            ? 'Chưa có mốc phát sinh'
            : 'Đỉnh: ${formatKwh(peak.kwh)} kWh (${peak.label})',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final wide = width >= 900;
        final columns = wide ? 4 : (width >= 580 ? 2 : 1);
        final cardWidth = (width - (columns - 1) * AppSpacing.md) / columns;
        final monthlySection = monthlyUsage.when(
          loading: () => const DashboardSurface(
            child: Text('Đang tải điện năng tích lũy tháng này…'),
          ),
          error: (_, _) => const DashboardSurface(
            child: Text('Chưa tải được điện năng tích lũy tháng này.'),
          ),
          data: (kwh) => _EvnTierLadderCard(
            totalKwh: kwh,
            split: computeEvnCostSplit(kwh),
            isMonthly: summary.period != '30D',
          ),
        );
        final chartSection = _EnergyChartCard(
          key: ValueKey(summary.period),
          timeSeries: points,
          period: summary.period,
          comparisonPercent: comparisonPercent,
          average: average ?? 0,
          peak: peak,
        );

        return Column(
          spacing: AppSpacing.lg,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide)
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                children: [
                  for (final card in cards)
                    SizedBox(width: cardWidth, child: card),
                ],
              )
            else ...[
              _MobileEnergyHeroCard(
                summary: summary,
                comparisonPercent: comparisonPercent,
                isReduced: isReduced,
              ),
              _MobileSecondaryStatsPair(
                summary: summary,
                average: average,
                peak: peak,
                compact: width < 310,
              ),
            ],
            if (wide)
              _EnergySectionPair(
                wide: true,
                leadingFlex: 8,
                first: chartSection,
                second: monthlySection,
              )
            else ...[
              monthlySection,
              chartSection,
            ],
            _EnergySectionPair(
              wide: wide,
              leadingFlex: 7,
              first: _TopConsumersBreakdownCard(
                key: ValueKey(summary.period),
                breakdown: data.breakdown,
                summary: summary,
                animation: barAnim,
              ),
              second: _RoomEnergyCard(
                breakdown: data.breakdown,
                totalKwh: summary.totalKwh,
              ),
            ),
            _EnergySavingsTipCard(data: data),
          ],
        );
      },
    );
  }
}

class _MobileEnergyHeroCard extends StatelessWidget {
  const _MobileEnergyHeroCard({
    required this.summary,
    required this.comparisonPercent,
    required this.isReduced,
  });

  final EnergySummaryModel summary;
  final double comparisonPercent;
  final bool isReduced;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [DashboardPalette.accent, DashboardPalette.accentDark],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22176586),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                'Tiền điện tạm tính',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: Colors.white.withValues(alpha: 0.88),
                  fontWeight: FontWeight.w600,
                ),
              ),
              Wrap(
                spacing: 6,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      'Bậc ${summary.currentTier}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (comparisonPercent != 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isReduced
                            ? const Color(0x336EDFA3)
                            : const Color(0x33FDA4AF),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        '${isReduced ? '' : '+'}${comparisonPercent.toStringAsFixed(1)}%',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatVnd(summary.estimatedCostVnd),
              style: theme.textTheme.displaySmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Đã gồm VAT 8%',
            style: theme.textTheme.bodySmall?.copyWith(
              color: Colors.white.withValues(alpha: 0.78),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Điện năng tiêu thụ',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                    Text(
                      '${formatKwh(summary.totalKwh)} kWh',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                Text(
                  'Hoạt động: ${summary.activeDeviceCount}/${summary.totalDeviceCount}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MobileSecondaryStatsPair extends StatelessWidget {
  const _MobileSecondaryStatsPair({
    required this.summary,
    required this.average,
    required this.peak,
    required this.compact,
  });

  final EnergySummaryModel summary;
  final double? average;
  final EnergyTimeSeriesPointModel? peak;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final projectedCard = _CompactStatTile(
      icon: Icons.trending_up_rounded,
      iconColor: DashboardPalette.accent,
      label: 'Dự báo cuối tháng',
      value: '${formatKwh(summary.projectedMonthKwh)} kWh',
      detail: 'Ước tính: ${formatVnd(summary.projectedMonthCostVnd)}',
    );
    final avgCard = _CompactStatTile(
      icon: Icons.show_chart_rounded,
      iconColor: DashboardPalette.highlight,
      label: 'Trung bình & đỉnh mốc',
      value: average == null ? '—' : '${formatKwh(average)} kWh/mốc',
      detail: peak == null
          ? 'Chưa có mốc phát sinh'
          : 'Đỉnh: ${formatKwh(peak!.kwh)} kWh (${peak!.label})',
    );
    if (compact) {
      return Column(
        spacing: AppSpacing.sm,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [projectedCard, avgCard],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: projectedCard),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: avgCard),
      ],
    );
  }
}

class _CompactStatTile extends StatelessWidget {
  const _CompactStatTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.detail,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DashboardSurface(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: iconColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: DashboardPalette.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: DashboardPalette.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            detail,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              color: DashboardPalette.muted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _EnergySectionPair extends StatelessWidget {
  const _EnergySectionPair({
    required this.wide,
    required this.leadingFlex,
    required this.first,
    required this.second,
  });

  final bool wide;
  final int leadingFlex;
  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    if (wide) {
      return Row(
        spacing: AppSpacing.lg,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: leadingFlex, child: first),
          Expanded(flex: 12 - leadingFlex, child: second),
        ],
      );
    }
    return Column(
      spacing: AppSpacing.lg,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [first, second],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// KPI Card
// ─────────────────────────────────────────────────────────────────────
class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    this.unit = '',
    required this.detail,
    this.badgeText,
    this.badgeColor = DashboardPalette.positive,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String unit;
  final String detail;
  final String? badgeText;
  final Color badgeColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DashboardSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: DashboardPalette.muted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  color: iconColor.withValues(alpha: 0.10),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                text: value,
                children: [
                  if (unit.isNotEmpty)
                    TextSpan(
                      text: ' $unit',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: iconColor,
                      ),
                    ),
                ],
              ),
              maxLines: 1,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: unit.isEmpty ? iconColor : DashboardPalette.ink,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                detail,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: DashboardPalette.muted,
                ),
              ),
              if (badgeText case final badge?)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Text(
                    badge,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: badgeColor,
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

// ─────────────────────────────────────────────────────────────────────
// EVN Tier Ladder Card (Bậc 1 - Bậc 6)
// ─────────────────────────────────────────────────────────────────────
class _EvnTierLadderCard extends StatelessWidget {
  const _EvnTierLadderCard({
    required this.totalKwh,
    required this.split,
    required this.isMonthly,
  });

  final double totalKwh;
  final EvnCostSplitResult split;
  final bool isMonthly;

  Color _getTierColor(int tier) {
    switch (tier) {
      case 1:
      case 2:
        return DashboardPalette.positive;
      case 3:
      case 4:
        return DashboardPalette.warning;
      case 5:
      case 6:
      default:
        return DashboardPalette.error;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const accent = DashboardPalette.accent;
    final currentTier = split.computedTier;
    final tierColor = _getTierColor(currentTier);

    return DashboardSurface(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: DashboardPalette.accentSoft,
                        borderRadius: BorderRadius.circular(AppRadius.sm + 2),
                      ),
                      child: const Icon(
                        Icons.layers_rounded,
                        color: accent,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Flexible(
                      child: Text(
                        'Bậc thang EVN',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm + 2,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: tierColor.withValues(alpha: 0.14),
                  border: Border.all(color: tierColor.withValues(alpha: 0.45)),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  'Bậc $currentTier',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: tierColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Current tier progress bar
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              Text(
                '${isMonthly ? 'Tích lũy tháng này' : 'Mức tích lũy'}: '
                '${formatKwh(totalKwh)} kWh',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                currentTier == 6
                    ? '100% (Bậc kịch trần)'
                    : '${split.progressInCurrentTier.toStringAsFixed(0)}% bậc hiện tại',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: DashboardPalette.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: LinearProgressIndicator(
              value: split.progressInCurrentTier / 100,
              minHeight: 8,
              backgroundColor: DashboardPalette.tint,
              valueColor: AlwaysStoppedAnimation<Color>(tierColor),
            ),
          ),
          const SizedBox(height: AppSpacing.sm + 2),

          // Guidance box
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm + 2),
            decoration: BoxDecoration(
              color: tierColor.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: tierColor.withValues(alpha: 0.24)),
            ),
            child: Row(
              children: [
                Icon(
                  currentTier == 6
                      ? Icons.warning_amber_rounded
                      : Icons.info_outline_rounded,
                  color: tierColor,
                  size: 16,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    currentTier == 6
                        ? 'Đang ở bậc giá cao nhất (>400 kWh: 3.302 đ/kWh). Hãy kích hoạt kịch bản ngắt tải đỉnh.'
                        : 'Còn ${formatKwh(split.kwhLeftToNextTier)} kWh nữa sẽ chuyển lên Bậc ${currentTier + 1} (${formatVnd(split.nextTierPrice)}/kWh).',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      color: tierColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),

          // Mobile-first action opening native Bottom Sheet for 6 EVN tiers + VAT
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: DashboardPalette.accentSoft,
                foregroundColor: DashboardPalette.accent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
              ),
              onPressed: () => _showEvnBreakdownSheet(context),
              icon: const Icon(Icons.layers_outlined, size: 18),
              label: const Text(
                'Xem chi tiết 6 bậc EVN & VAT',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showEvnBreakdownSheet(BuildContext context) {
    final theme = Theme.of(context);
    final currentTier = split.computedTier;
    final tierColor = _getTierColor(currentTier);

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: DashboardPalette.surface,
      builder: (sheetContext) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          builder: (_, controller) => ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.xl,
            ),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Bảng giá bậc thang EVN',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: DashboardPalette.ink,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: tierColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      'Bậc $currentTier',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: tierColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${isMonthly ? 'Tích lũy tháng này' : 'Mức tích lũy'}: '
                '${formatKwh(totalKwh)} kWh',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: DashboardPalette.muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              for (final tier in split.tierCosts) ...[
                Builder(
                  builder: (_) {
                    final tierDef = evnTiers[tier.tier - 1];
                    final isCurrent = tier.tier == currentTier;
                    final color = _getTierColor(tier.tier);
                    final fillRatio = tierDef.capacityKwh.isFinite
                        ? (tier.kwhInTier / tierDef.capacityKwh).clamp(0.0, 1.0)
                        : (tier.kwhInTier > 0 ? 1.0 : 0.0);
                    return Container(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? color.withValues(alpha: 0.08)
                            : DashboardPalette.tint,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(
                          color: isCurrent
                              ? color.withValues(alpha: 0.4)
                              : DashboardPalette.border,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                '${tier.label} · ${tier.rangeLabel}',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: isCurrent
                                      ? color
                                      : DashboardPalette.ink,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${tier.pricePerKwh.round()} đ/kWh',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: DashboardPalette.muted,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            child: LinearProgressIndicator(
                              value: fillRatio,
                              minHeight: 6,
                              backgroundColor: Colors.white,
                              valueColor: AlwaysStoppedAnimation<Color>(color),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                tierDef.capacityKwh.isFinite
                                    ? '${formatKwh(tier.kwhInTier)} / ${tierDef.capacityKwh.round()} kWh'
                                    : '${formatKwh(tier.kwhInTier)} kWh',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              Text(
                                formatVnd(tier.costVnd),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: isCurrent
                                      ? color
                                      : DashboardPalette.ink,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
              const Divider(height: AppSpacing.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Thuế GTGT (VAT 8%)'),
                  Text(
                    formatVnd(split.vatVnd),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Tổng cộng (gồm VAT)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    formatVnd(split.totalCostWithVatVnd),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: tierColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Interactive Energy Chart Card
// ─────────────────────────────────────────────────────────────────────
class _EnergyChartCard extends StatefulWidget {
  const _EnergyChartCard({
    required this.timeSeries,
    required this.period,
    required this.comparisonPercent,
    required this.average,
    required this.peak,
    super.key,
  });

  final List<EnergyTimeSeriesPointModel> timeSeries;
  final String period;
  final double comparisonPercent;
  final double average;
  final EnergyTimeSeriesPointModel? peak;

  @override
  State<_EnergyChartCard> createState() => _EnergyChartCardState();
}

class _EnergyChartCardState extends State<_EnergyChartCard> {
  int? _selectedIndex;

  void _select(int? index) {
    if (_selectedIndex != index) setState(() => _selectedIndex = index);
  }

  String _pointLabel(EnergyTimeSeriesPointModel point) =>
      '${point.label} • ${formatKwh(point.kwh)} kWh • ${formatVnd(point.costVnd)}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final points = widget.timeSeries;
    final comparison = widget.comparisonPercent;
    final title = switch (widget.period) {
      '24H' => 'Biểu đồ tiêu thụ 24 giờ',
      '7D' => 'Biểu đồ tiêu thụ 7 ngày',
      _ => 'Biểu đồ tiêu thụ tháng này',
    };
    final peak = widget.peak;
    final selectedIndex = _selectedIndex;
    final selected = selectedIndex != null && selectedIndex < points.length
        ? points[selectedIndex]
        : null;
    final hasUsage = peak != null && widget.average * points.length > 0.001;

    return DashboardSurface(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              const Icon(Icons.schedule, color: DashboardPalette.warning),
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (comparison != 0)
                Text(
                  '${comparison > 0 ? '+' : ''}${comparison.toStringAsFixed(1)}%',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: comparison > 0
                        ? DashboardPalette.error
                        : DashboardPalette.positive,
                  ),
                ),
            ],
          ),
          const Divider(),
          if (!hasUsage)
            const SizedBox(
              height: 180,
              child: Center(
                child: Text(
                  'Chưa có dữ liệu tiêu thụ điện trong chu kỳ này',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else ...[
            Text(
              selected == null
                  ? 'TB ${formatKwh(widget.average)} kWh • '
                        'Đỉnh ${formatKwh(peak.kwh)} kWh'
                  : _pointLabel(selected),
              style: theme.textTheme.labelMedium?.copyWith(
                color: selected == null
                    ? DashboardPalette.muted
                    : DashboardPalette.warning,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(
              height: 210,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  void selectAt(double x) {
                    final fraction =
                        (x - _TimeSeriesChartPainter.left) /
                        _TimeSeriesChartPainter.plotWidth(width);
                    _select(
                      (fraction * (points.length - 1)).round().clamp(
                        0,
                        points.length - 1,
                      ),
                    );
                  }

                  final next = math.min(
                    (selectedIndex ?? -1) + 1,
                    points.length - 1,
                  );
                  final previous = math
                      .max((selectedIndex ?? points.length) - 1, 0)
                      .clamp(0, points.length - 1);
                  return Semantics(
                    label: title,
                    value: selected == null
                        ? 'Chưa chọn mốc'
                        : _pointLabel(selected),
                    increasedValue: _pointLabel(points[next]),
                    decreasedValue: _pointLabel(points[previous]),
                    onIncrease: () => _select(next),
                    onDecrease: () => _select(previous),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (details) => selectAt(details.localPosition.dx),
                      onHorizontalDragStart: (details) =>
                          selectAt(details.localPosition.dx),
                      onHorizontalDragUpdate: (details) =>
                          selectAt(details.localPosition.dx),
                      child: CustomPaint(
                        key: const ValueKey('energy-trend-chart'),
                        painter: _TimeSeriesChartPainter(
                          points: points,
                          average: widget.average,
                          peakIndex: points.indexOf(peak),
                          labelStyle: TextStyle(
                            fontFamily: theme.textTheme.bodySmall?.fontFamily,
                            fontSize: 10,
                            color: DashboardPalette.muted,
                          ),
                          selectedIndex: selected == null
                              ? null
                              : selectedIndex,
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TimeSeriesChartPainter extends CustomPainter {
  const _TimeSeriesChartPainter({
    required this.points,
    required this.average,
    required this.peakIndex,
    required this.labelStyle,
    required this.selectedIndex,
  });

  static const left = 37.0;
  static const right = 18.0;

  static double plotWidth(double width) => math.max(1, width - left - right);

  final List<EnergyTimeSeriesPointModel> points;
  final double average;
  final int peakIndex;
  final TextStyle labelStyle;
  final int? selectedIndex;

  void _label(Canvas canvas, String label, Offset center) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: labelStyle),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
      textAlign: TextAlign.center,
    )..layout(maxWidth: 48);
    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
    painter.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final width = plotWidth(size.width);
    const top = 10.0;
    final bottom = size.height - 22;
    final height = bottom - top;
    final maxKwh = math.max(0.5, points[peakIndex].kwh * 1.18);
    final grid = Paint()..color = DashboardPalette.border;
    final line = Paint()
      ..color = DashboardPalette.accent
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    double yAt(double kwh) => bottom - math.max(0, kwh) / maxKwh * height;

    for (var i = 0; i <= 3; i++) {
      final kwh = maxKwh * i / 3;
      final y = yAt(kwh);
      canvas.drawLine(Offset(left, y), Offset(left + width, y), grid);
      _label(canvas, kwh.toStringAsFixed(kwh >= 10 ? 0 : 1), Offset(15, y));
    }

    final pixels = [
      for (final (index, point) in points.indexed)
        Offset(
          left +
              width * (points.length == 1 ? .5 : index / (points.length - 1)),
          yAt(point.kwh),
        ),
    ];
    final path = Path()..moveTo(pixels.first.dx, pixels.first.dy);
    for (var i = 0; i < pixels.length - 1; i++) {
      final p0 = pixels[math.max(0, i - 1)];
      final p1 = pixels[i];
      final p2 = pixels[i + 1];
      final p3 = pixels[math.min(pixels.length - 1, i + 2)];
      final start = p1 + (p2 - p0) / 6;
      final end = p2 - (p3 - p1) / 6;
      path.cubicTo(
        start.dx,
        start.dy.clamp(top, bottom),
        end.dx,
        end.dy.clamp(top, bottom),
        p2.dx,
        p2.dy,
      );
    }
    final area = Path.from(path)
      ..lineTo(pixels.last.dx, bottom)
      ..lineTo(pixels.first.dx, bottom)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x3D5BC0EB), Color(0x005BC0EB)],
        ).createShader(Rect.fromLTWH(left, top, width, height)),
    );

    final averageY = yAt(average);
    final averageLine = Paint()..color = DashboardPalette.accent;
    for (var x = left; x < left + width; x += 8) {
      canvas.drawLine(
        Offset(x, averageY),
        Offset(math.min(x + 4, left + width), averageY),
        averageLine,
      );
    }
    _badgePill(
      canvas,
      'TB',
      Offset(left + width - 16, averageY - 10),
      DashboardPalette.accent,
    );

    canvas.drawPath(path, line);
    canvas.drawCircle(
      pixels[peakIndex],
      4.5,
      Paint()..color = DashboardPalette.error,
    );
    final peakPixel = pixels[peakIndex];
    final peakBadgeX = peakPixel.dx.clamp(left + 20, left + width - 20);
    final peakBadgeY = math.max(top + 8, peakPixel.dy - 14);
    _badgePill(
      canvas,
      'Đỉnh',
      Offset(peakBadgeX, peakBadgeY),
      DashboardPalette.error,
    );

    final labelCount = math.min(points.length, width >= 360 ? 7 : 4);
    for (var i = 0; i < labelCount; i++) {
      final index = labelCount == 1
          ? 0
          : (i * (points.length - 1) / (labelCount - 1)).round();
      _label(
        canvas,
        points[index].label,
        Offset(pixels[index].dx, size.height - 10),
      );
    }

    final index = selectedIndex;
    if (index != null) {
      final selected = pixels[index];
      final marker = Paint()..color = DashboardPalette.warning;
      canvas.drawLine(
        Offset(selected.dx, top),
        Offset(selected.dx, bottom),
        marker,
      );
      canvas.drawCircle(selected, 6, Paint()..color = Colors.white);
      canvas.drawCircle(selected, 4, marker);
    }
  }

  void _badgePill(Canvas canvas, String text, Offset center, Color color) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: center,
        width: painter.width + 10,
        height: painter.height + 4,
      ),
      const Radius.circular(999),
    );
    canvas.drawRRect(rect, Paint()..color = color);
    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
    painter.dispose();
  }

  @override
  bool shouldRepaint(_TimeSeriesChartPainter old) =>
      old.points != points ||
      old.average != average ||
      old.peakIndex != peakIndex ||
      old.labelStyle != labelStyle ||
      old.selectedIndex != selectedIndex;
}

// ─────────────────────────────────────────────────────────────────────
// Top Consumers Breakdown Card
// ─────────────────────────────────────────────────────────────────────
class _TopConsumersBreakdownCard extends StatefulWidget {
  const _TopConsumersBreakdownCard({
    required this.breakdown,
    required this.summary,
    required this.animation,
    super.key,
  });

  final List<DeviceEnergyBreakdownModel> breakdown;
  final EnergySummaryModel summary;
  final Animation<double> animation;

  @override
  State<_TopConsumersBreakdownCard> createState() =>
      _TopConsumersBreakdownCardState();
}

class _TopConsumersBreakdownCardState
    extends State<_TopConsumersBreakdownCard> {
  bool _showZeroDevices = false;
  String? _selectedDeviceId;

  static const colors = [
    Color(0xFFF59E0B),
    Color(0xFF06B6D4),
    Color(0xFF10B981),
    Color(0xFF8B5CF6),
    Color(0xFFF43F5E),
    Color(0xFF3B82F6),
    Color(0xFFEC4899),
    Color(0xFF14B8A6),
    Color(0xFFEAB308),
    Color(0xFF6366F1),
  ];

  void _toggleDevice(String id) {
    setState(() => _selectedDeviceId = _selectedDeviceId == id ? null : id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sorted = [...widget.breakdown]
      ..sort((a, b) => b.kwh.compareTo(a.kwh));
    final active = sorted.where((item) => item.kwh > 0.001).toList();
    final visible = _showZeroDevices ? sorted : active;
    final zeroCount = sorted.length - active.length;
    final shares = active.map((item) => item.kwh).toList();
    final measured = shares.fold(0.0, (sum, kwh) => sum + kwh);
    final selected = visible
        .where((item) => item.deviceId == _selectedDeviceId)
        .firstOrNull;
    final total = widget.summary.totalKwh;
    final selectedColor = selected == null ? -1 : active.indexOf(selected);

    return DashboardSurface(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.xs,
                children: [
                  const Icon(
                    Icons.donut_large_rounded,
                    color: DashboardPalette.warning,
                    size: 20,
                  ),
                  Text(
                    'Theo thiết bị',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              if (selected == null)
                Text(
                  '${active.length} thiết bị tiêu thụ',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: DashboardPalette.muted,
                  ),
                )
              else
                TextButton(
                  onPressed: () => _toggleDevice(selected.deviceId),
                  child: const Text('Bỏ ghim'),
                ),
            ],
          ),
          const Divider(),
          if (sorted.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Text(
                'Chưa có dữ liệu tiêu thụ điện của thiết bị trong khoảng thời gian này.',
                textAlign: TextAlign.center,
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final donut = Center(
                  child: SizedBox.square(
                    dimension: 188,
                    child: GestureDetector(
                      excludeFromSemantics: true,
                      onTapUp: (details) {
                        const center = Offset(94, 94);
                        final offset = details.localPosition - center;
                        if ((offset.distance - 82).abs() > 14) return;
                        final angle =
                            (offset.direction + math.pi / 2) % (math.pi * 2);
                        var end = 0.0;
                        for (final (index, share) in shares.indexed) {
                          end += share / measured * math.pi * 2;
                          if (angle < end) {
                            _toggleDevice(active[index].deviceId);
                            return;
                          }
                        }
                      },
                      child: CustomPaint(
                        painter: _DeviceSharePainter(
                          shares,
                          measured,
                          selectedColor,
                        ),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(27),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  selected?.deviceName ?? 'Tổng tiêu thụ',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelMedium,
                                ),
                                Text(
                                  '${formatKwh(selected?.kwh ?? total)} kWh',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  selected != null
                                      ? '${selected.percentage.toStringAsFixed(1)}% • ${formatVnd(selected.costVnd)}'
                                      : total <= 0
                                      ? 'Chưa phát sinh tiêu thụ'
                                      : formatVnd(
                                          widget.summary.estimatedCostVnd,
                                        ),
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: DashboardPalette.positive,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
                final rows = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.sm,
                  children: [
                    for (final (index, item) in visible.indexed)
                      _EnergyBreakdownRow(
                        color: colors[index % colors.length],
                        title: item.deviceName,
                        subtitle: [
                          item.roomName.isNotEmpty
                              ? item.roomName
                              : item.deviceType,
                          if (item.totalOnHours > 0)
                            '${item.totalOnHours.toStringAsFixed(1)} giờ',
                        ].join(' • '),
                        kwh: item.kwh,
                        percentage: item.percentage,
                        cost: item.costVnd,
                        animation: widget.animation,
                        selected: item == selected,
                        onTap: () => _toggleDevice(item.deviceId),
                      ),
                    if (zeroCount > 0)
                      TextButton(
                        onPressed: () => setState(() {
                          _showZeroDevices = !_showZeroDevices;
                          if (!_showZeroDevices && !active.contains(selected)) {
                            _selectedDeviceId = null;
                          }
                        }),
                        child: Text(
                          _showZeroDevices
                              ? 'Ẩn các thiết bị 0 kWh'
                              : 'Xem thêm $zeroCount thiết bị chưa tiêu thụ điện (0 kWh)',
                          textAlign: TextAlign.center,
                        ),
                      ),
                  ],
                );
                if (constraints.maxWidth >= 460) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpacing.lg,
                    children: [
                      donut,
                      Expanded(child: rows),
                    ],
                  );
                }
                return Column(spacing: AppSpacing.md, children: [donut, rows]);
              },
            ),
        ],
      ),
    );
  }
}

class _DeviceSharePainter extends CustomPainter {
  const _DeviceSharePainter(this.shares, this.total, this.selectedIndex);

  final List<double> shares;
  final double total;
  final int selectedIndex;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = (Offset.zero & size).deflate(12);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 20
      ..color = DashboardPalette.border;
    canvas.drawOval(ring, paint);
    var start = -math.pi / 2;
    for (final (index, share) in shares.indexed) {
      final sweep = share / total * 2 * math.pi;
      final colors = _TopConsumersBreakdownCardState.colors;
      paint
        ..strokeWidth = index == selectedIndex ? 24 : 20
        ..color = colors[index % colors.length].withValues(
          alpha: selectedIndex < 0 || index == selectedIndex ? 1 : .35,
        );
      final gap = shares.length == 1 ? 0.0 : math.min(0.035, sweep / 2);
      canvas.drawArc(ring, start + gap / 2, sweep - gap, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DeviceSharePainter oldDelegate) =>
      oldDelegate.shares != shares ||
      oldDelegate.total != total ||
      oldDelegate.selectedIndex != selectedIndex;
}

class _RoomEnergyCard extends StatelessWidget {
  const _RoomEnergyCard({required this.breakdown, required this.totalKwh});

  final List<DeviceEnergyBreakdownModel> breakdown;
  final double totalKwh;

  static const colors = [
    Color(0xFFF59E0B),
    Color(0xFF3B82F6),
    Color(0xFF10B981),
    Color(0xFF8B5CF6),
    Color(0xFFEC4899),
    Color(0xFF06B6D4),
    Color(0xFFF43F5E),
    Color(0xFF14B8A6),
  ];

  @override
  Widget build(BuildContext context) {
    final rooms = <String, (double kwh, double cost, int devices)>{};
    for (final device in breakdown) {
      final name = device.roomName.trim();
      final room = name.isEmpty ? 'Chưa phân phòng' : name;
      final (kwh, cost, count) = rooms[room] ?? (0.0, 0.0, 0);
      rooms[room] = (kwh + device.kwh, cost + device.costVnd, count + 1);
    }
    final sorted = rooms.entries.where((room) => room.value.$1 > 0.001).toList()
      ..sort((a, b) => b.value.$1.compareTo(a.value.$1));
    final measured = totalKwh > 0
        ? totalKwh
        : sorted.fold<double>(0, (sum, room) => sum + room.value.$1);
    final text = Theme.of(context).textTheme;

    return DashboardSurface(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.xs,
                children: [
                  const Icon(
                    Icons.home_outlined,
                    color: DashboardPalette.accent,
                    size: 20,
                  ),
                  Text(
                    'Theo phòng',
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              Text(
                '${sorted.length} phòng đang dùng',
                style: text.bodySmall?.copyWith(color: DashboardPalette.muted),
              ),
            ],
          ),
          const Divider(),
          if (sorted.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Text(
                'Chưa có dữ liệu tiêu thụ điện theo từng khu vực.',
                textAlign: TextAlign.center,
              ),
            ),
          for (final (index, room) in sorted.indexed)
            _EnergyBreakdownRow(
              color: colors[index % colors.length],
              title: room.key,
              subtitle: '${room.value.$3} thiết bị ghi nhận',
              kwh: room.value.$1,
              percentage: room.value.$1 / measured * 100,
              cost: room.value.$2,
            ),
        ],
      ),
    );
  }
}

class _EnergyBreakdownRow extends StatelessWidget {
  const _EnergyBreakdownRow({
    required this.color,
    required this.title,
    required this.subtitle,
    required this.kwh,
    required this.percentage,
    required this.cost,
    this.animation,
    this.selected = false,
    this.onTap,
  });

  final Color color;
  final String title;
  final String subtitle;
  final double kwh;
  final double percentage;
  final double cost;
  final Animation<double>? animation;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final borderRadius = BorderRadius.circular(AppRadius.md);
    final progress = (percentage / 100).clamp(0.0, 1.0);
    Widget bar(double factor) => LinearProgressIndicator(
      value: progress * factor,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      minHeight: 5,
      color: color,
      backgroundColor: DashboardPalette.border,
    );

    final details = Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        spacing: AppSpacing.xs,
        children: [
          Row(
            spacing: AppSpacing.sm,
            children: [
              Icon(Icons.circle, color: color, size: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(
                        color: DashboardPalette.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${formatKwh(kwh)} kWh',
                    style: text.labelMedium?.copyWith(
                      color: DashboardPalette.warning,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${percentage.toStringAsFixed(1)}% • ${formatVnd(cost)}',
                    style: text.labelSmall?.copyWith(
                      color: DashboardPalette.positive,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (animation case final effect?)
            AnimatedBuilder(
              animation: effect,
              builder: (context, _) => bar(effect.value),
            )
          else
            bar(1),
        ],
      ),
    );

    return Material(
      color: selected ? DashboardPalette.accentSoft : DashboardPalette.tint,
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: BorderSide(
          color: selected ? DashboardPalette.accent : DashboardPalette.border,
        ),
      ),
      child: onTap == null
          ? details
          : Semantics(
              selected: selected,
              button: true,
              child: InkWell(
                borderRadius: borderRadius,
                onTap: onTap,
                child: details,
              ),
            ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Demand Response & Peak Shaving Card (UC-ENG-03)
// ─────────────────────────────────────────────────────────────────────
class _DemandResponseSection extends ConsumerStatefulWidget {
  const _DemandResponseSection({super.key});

  @override
  ConsumerState<_DemandResponseSection> createState() =>
      _DemandResponseSectionState();
}

class _DemandResponseSectionState
    extends ConsumerState<_DemandResponseSection> {
  bool _initialized = false;
  bool _enabled = true;
  double _thresholdWatts = 4000;
  String _mode = 'AUTO_SHED';
  bool _isSaving = false;
  bool _isEvaluating = false;
  DemandResponseEvaluationModel? _evaluation;

  void _syncFromSettings(DemandResponseSettingsModel? settings) {
    if (settings == null) return;
    _initialized = true;
    _enabled = settings.enabled;
    _thresholdWatts = settings.peakThresholdWatts.clamp(1500.0, 8000.0);
    _mode = settings.mode == 'ALERT_ONLY' ? 'ALERT_ONLY' : 'AUTO_SHED';
  }

  Future<void> _saveSettings() async {
    setState(() => _isSaving = true);
    try {
      final homeId = ref.read(currentHomeIdProvider);
      final updated = await ref
          .read(energyRepositoryProvider)
          .updateDemandResponseSettings(
            homeId: homeId,
            settings: DemandResponseSettingsModel(
              homeId: homeId,
              enabled: _enabled,
              peakThresholdWatts: _thresholdWatts,
              mode: _mode,
            ),
          );
      if (mounted) {
        ref.invalidate(demandResponseSettingsProvider);
        setState(() {
          _enabled = updated.enabled;
          _thresholdWatts = updated.peakThresholdWatts.clamp(1500.0, 8000.0);
          _mode = updated.mode;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: DashboardPalette.positive,
            content: Text(
              'Đã lưu ngưỡng cắt tải: ${(_thresholdWatts / 1000).toStringAsFixed(1)} kW (${_mode == 'AUTO_SHED' ? 'Tự động ngắt' : 'Chỉ cảnh báo'})',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: DashboardPalette.error,
            content: Text('Không thể lưu cấu hình cắt tải: $e'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _evaluatePeak({double? simulatedWatts}) async {
    setState(() => _isEvaluating = true);
    try {
      final homeId = ref.read(currentHomeIdProvider);
      final res = await ref
          .read(energyRepositoryProvider)
          .evaluateDemandResponse(
            homeId: homeId,
            simulatedWatts: simulatedWatts,
          );
      if (mounted) {
        setState(() => _evaluation = res);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: res.status == 'PEAK_SHEDDING_EXECUTED'
                ? DashboardPalette.warning
                : DashboardPalette.positive,
            content: Text(
              res.message.isNotEmpty
                  ? res.message
                  : 'Đánh giá phụ tải: ${res.totalCurrentWatts.round()}W',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: DashboardPalette.error,
            content: Text('Lỗi đánh giá phụ tải: $e'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isEvaluating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const accent = DashboardPalette.accent;
    const mint = DashboardPalette.positive;
    const danger = DashboardPalette.error;
    final settingsAsync = ref.watch(demandResponseSettingsProvider);
    ref.listen(demandResponseSettingsProvider, (_, next) {
      if (next case AsyncData(:final value) when !next.isLoading) {
        _syncFromSettings(value);
      }
    });
    if (settingsAsync.isLoading && !_initialized) {
      return const _LoadingEnergySection();
    }
    if (settingsAsync.hasError) {
      return _ErrorEnergySection(
        error: settingsAsync.error.toString(),
        onRetry: () => ref.invalidate(demandResponseSettingsProvider),
      );
    }
    if (!_initialized) _syncFromSettings(settingsAsync.valueOrNull);

    final watts = _evaluation?.totalCurrentWatts ?? 0;
    final evaluatedThreshold =
        _evaluation?.peakThresholdWatts ?? _thresholdWatts;
    final load = evaluatedThreshold > 0 ? watts / evaluatedThreshold : 0.0;
    final isOverload = load > 1;
    final loadColor = isOverload
        ? danger
        : load >= .75
        ? DashboardPalette.warning
        : mint;

    return DashboardSurface(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: DashboardPalette.warningSoft,
                  borderRadius: BorderRadius.circular(AppRadius.sm + 2),
                ),
                child: const Icon(
                  Icons.speed_rounded,
                  color: DashboardPalette.warning,
                  size: 18,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bảo vệ quá tải & cắt tải đỉnh',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Bảo vệ quá tải theo 4 mức ưu tiên thiết bị',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.62,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: _enabled,
                onChanged: _isSaving
                    ? null
                    : (val) => setState(() => _enabled = val),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const Divider(),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: DashboardPalette.tint,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: DashboardPalette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.sm,
              children: [
                Text(
                  'Công suất phụ tải tức thời: ${watts >= 1000 ? '${(watts / 1000).toStringAsFixed(2)} kW' : '${watts.round()} W'}',
                  style: theme.textTheme.labelLarge,
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    return Stack(
                      children: [
                        LinearProgressIndicator(
                          value: (watts / 8000).clamp(0.0, 1.0),
                          minHeight: 12,
                          color: loadColor,
                          backgroundColor: DashboardPalette.border,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        Positioned(
                          left:
                              (evaluatedThreshold / 8000).clamp(0.0, 1.0) *
                              (constraints.maxWidth - 2),
                          top: 0,
                          bottom: 0,
                          child: const ColoredBox(
                            color: accent,
                            child: SizedBox(width: 2),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                Wrap(
                  spacing: AppSpacing.sm,
                  children: [
                    Text(
                      _evaluation == null
                          ? 'Chưa chạy thử nghiệm'
                          : '${(load * 100).round()}% ngưỡng ngắt',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: loadColor,
                      ),
                    ),
                    Text(
                      _enabled
                          ? (_mode == 'AUTO_SHED'
                                ? 'Tự ngắt tải'
                                : 'Chỉ cảnh báo')
                          : 'Đã tắt bảo vệ',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: DashboardPalette.muted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Ngưỡng công suất đỉnh
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AppSpacing.sm,
            children: [
              Text(
                'Ngưỡng công suất đỉnh:',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '${(_thresholdWatts / 1000).toStringAsFixed(1)} kW (${_thresholdWatts.round()}W)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Slider(
            value: _thresholdWatts,
            min: 1500,
            max: 8000,
            divisions: 26,
            label: '${(_thresholdWatts / 1000).toStringAsFixed(1)} kW',
            onChanged: _isSaving
                ? null
                : (val) => setState(() => _thresholdWatts = val),
          ),
          const SizedBox(height: AppSpacing.sm + 4),

          // Mức khuyên dùng nhanh
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs + 2,
            children: [
              for (final preset in <(String, double)>[
                ('3.0 kW (Tiết kiệm)', 3000),
                ('4.0 kW (Chuẩn)', 4000),
                ('6.0 kW (Biệt thự)', 6000),
              ])
                ChoiceChip(
                  label: Text(preset.$1),
                  selected: (_thresholdWatts - preset.$2).abs() < 50,
                  onSelected: _isSaving
                      ? null
                      : (_) {
                          setState(() => _thresholdWatts = preset.$2);
                        },
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm + 4),

          // Chế độ xử lý
          SegmentedButton<String>(
            showSelectedIcon: false,
            expandedInsets: EdgeInsets.zero,
            style: SegmentedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            ),
            segments: const [
              ButtonSegment(value: 'AUTO_SHED', label: Text('Tự động ngắt')),
              ButtonSegment(value: 'ALERT_ONLY', label: Text('Chỉ cảnh báo')),
            ],
            selected: {_mode},
            onSelectionChanged: _isSaving
                ? null
                : (selection) => setState(() => _mode = selection.single),
          ),
          const SizedBox(height: AppSpacing.sm + 4),

          // 4 tầng ưu tiên (lưới 2x2 khớp Web)
          Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _DrPriorityBadge(
                      label: '1. Khẩn cấp (Cấm ngắt)',
                      color: danger,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs + 2),
                  Expanded(
                    child: _DrPriorityBadge(
                      label: '2. Cốt lõi (24/7)',
                      color: accent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs + 2),
              const Row(
                children: [
                  Expanded(
                    child: _DrPriorityBadge(
                      label: '3. Tiện nghi (Đợt 2)',
                      color: DashboardPalette.warning,
                    ),
                  ),
                  SizedBox(width: AppSpacing.xs + 2),
                  Expanded(
                    child: _DrPriorityBadge(
                      label: '4. Phụ trợ (Ngắt trước)',
                      color: DashboardPalette.muted,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Nút Lưu & Thử nghiệm
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                    ),
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                  ),
                  onPressed: _isSaving || _isEvaluating ? null : _saveSettings,
                  icon: _isSaving
                      ? const SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_rounded, size: 16),
                  label: Text(
                    _isSaving ? 'Đang lưu...' : 'Lưu Hạn Mức',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                    ),
                    foregroundColor: accent,
                    side: BorderSide(color: accent.withValues(alpha: 0.45)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                  ),
                  onPressed: _isSaving || _isEvaluating
                      ? null
                      : () => _evaluatePeak(),
                  icon: const Icon(Icons.play_arrow_rounded, size: 16),
                  label: const Text(
                    'Đánh giá tải',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(38),
                    foregroundColor: DashboardPalette.warning,
                    side: BorderSide(
                      color: DashboardPalette.warning.withValues(alpha: 0.45),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                  ),
                  onPressed: _isSaving || _isEvaluating
                      ? null
                      : () => _evaluatePeak(simulatedWatts: 5500),
                  child: const Text(
                    'Thử 5.5 kW',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(38),
                    foregroundColor: danger,
                    side: BorderSide(color: danger.withValues(alpha: 0.45)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                  ),
                  onPressed: _isSaving || _isEvaluating
                      ? null
                      : () => _evaluatePeak(simulatedWatts: 6800),
                  child: const Text(
                    'Quá tải 6.8 kW',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),

          if (_evaluation != null) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm + 4),
              decoration: BoxDecoration(
                color: isOverload
                    ? DashboardPalette.warningSoft
                    : DashboardPalette.positiveSoft,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                  color: (isOverload ? DashboardPalette.warning : mint)
                      .withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _evaluation!.message.isNotEmpty
                        ? _evaluation!.message
                        : _evaluation!.status,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isOverload ? DashboardPalette.warning : mint,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Công suất đo: ${_evaluation!.totalCurrentWatts.round()}W / Ngưỡng: ${_evaluation!.peakThresholdWatts.round()}W • Đã hạ: -${_evaluation!.wattsSaved.round()}W',
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                  ),
                  if (_evaluation!.sheddedDevices.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: _evaluation!.sheddedDevices
                          .map(
                            (name) => Chip(
                              avatar: const Icon(
                                Icons.power_off_rounded,
                                size: 16,
                              ),
                              label: Text(name),
                              labelStyle: const TextStyle(color: danger),
                              backgroundColor: DashboardPalette.surface,
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DrPriorityBadge extends StatelessWidget {
  const _DrPriorityBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Energy Savings Tip
// ─────────────────────────────────────────────────────────────────────
class _EnergySavingsTipCard extends StatelessWidget {
  const _EnergySavingsTipCard({required this.data});

  final EnergyAnalyticsModel data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sorted = [...data.breakdown]..sort((a, b) => b.kwh.compareTo(a.kwh));
    final currentTier = data.summary.currentTier.clamp(1, evnTiers.length);
    final billingKwh = data.summary.period == '30D'
        ? data.summary.totalKwh
        : data.summary.projectedMonthKwh;
    final days = switch (data.summary.period) {
      '24H' => 1,
      '7D' => 7,
      _ => 30,
    };
    final ac = sorted.where((item) {
      final type = item.deviceType.toUpperCase();
      return item.costVnd > 5000 &&
          (type == 'AC' ||
              type.contains('AIR_CONDITION') ||
              type.contains('CLIMATE'));
    }).firstOrNull;
    final running = sorted.where((item) {
      return item.totalOnHours / days > 10 && item.costVnd > 8000;
    }).firstOrNull;
    final lights = sorted.where((item) {
      final type = item.deviceType.toUpperCase();
      return item.totalOnHours > 0 &&
          item.costVnd > 3000 &&
          (type.contains('LIGHT') ||
              type.contains('LAMP') ||
              type.contains('LED'));
    }).firstOrNull;
    final previousTier = currentTier >= 4 ? evnTiers[currentTier - 2] : null;
    final reduction = previousTier == null
        ? 0.0
        : billingKwh - previousTier.maxKwh;
    final tierSaving = previousTier == null
        ? 0.0
        : reduction *
              (evnTiers[currentTier - 1].pricePerKwh -
                  previousTier.pricePerKwh) *
              (1 + vatRate);
    final tips =
        <
          ({
            String label,
            String badge,
            String description,
            double saving,
            bool automation,
          })
        >[
          if (ac != null)
            (
              label: 'Tăng nhiệt độ cài đặt 1–2°C',
              badge: 'Điều hòa không khí',
              description:
                  '${ac.deviceName} đã tiêu thụ ${formatKwh(ac.kwh)} kWh. Có thể đặt ở mức 26–27°C và dùng thêm quạt.',
              saving: ac.costVnd * 0.06,
              automation: false,
            ),
          if (running != null)
            (
              label: 'Đặt lịch tắt thiết bị chạy nền',
              badge: 'Lịch hoạt động',
              description:
                  '${running.deviceName} chạy khoảng ${formatKwh(running.totalOnHours / days)} giờ/ngày. Hãy đặt lịch tắt khi vắng nhà hoặc ban đêm.',
              saving: running.costVnd * 0.20,
              automation: true,
            ),
          if (lights != null)
            (
              label: 'Giảm độ sáng hoặc dùng cảm biến',
              badge: 'Chiếu sáng',
              description:
                  '${lights.deviceName} đã tiêu thụ ${formatKwh(lights.kwh)} kWh. Thử giảm độ sáng hoặc bật chế độ tự tắt.',
              saving: lights.costVnd * 0.15,
              automation: false,
            ),
          if (previousTier != null && sorted.isNotEmpty && tierSaving > 5000)
            (
              label: 'Mục tiêu hạ về Bậc ${previousTier.tier} EVN',
              badge: 'Tối ưu hóa đơn',
              description:
                  'Giảm khoảng ${formatKwh(reduction)} kWh để tránh mức giá của Bậc $currentTier trong chu kỳ.',
              saving: tierSaving,
              automation: false,
            ),
        ];

    return DashboardSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: AppSpacing.sm,
            children: [
              const Icon(
                Icons.lightbulb_outline,
                color: DashboardPalette.positive,
              ),
              Expanded(
                child: Text(
                  'Gợi ý tiết kiệm điện',
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const Divider(),
          if (tips.isEmpty)
            const Text('Chưa có gợi ý dựa trên mức tiêu thụ của thiết bị.')
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth < 560 || tips.length == 1
                    ? 1
                    : (tips.length == 3 && constraints.maxWidth >= 760 ? 3 : 2);
                final width =
                    (constraints.maxWidth - AppSpacing.md * (columns - 1)) /
                    columns;
                return Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.md,
                  children: [
                    for (final tip in tips)
                      SizedBox(
                        width: width,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: DashboardPalette.tint,
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Column(
                              spacing: AppSpacing.xs,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: AppSpacing.sm,
                                  runSpacing: AppSpacing.xs,
                                  children: [
                                    Text(
                                      tip.badge,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: DashboardPalette.positive,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    Text(
                                      'Tiết kiệm khoảng ${formatVnd(tip.saving)}',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: DashboardPalette.positive,
                                          ),
                                    ),
                                  ],
                                ),
                                Text(
                                  tip.label,
                                  style: theme.textTheme.labelLarge,
                                ),
                                Text(
                                  tip.description,
                                  style: theme.textTheme.bodySmall,
                                ),
                                if (tip.automation)
                                  TextButton(
                                    onPressed: () =>
                                        context.push('/automation-rules'),
                                    child: const Text('Tạo quy tắc tự động'),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Loading & Error States
// ─────────────────────────────────────────────────────────────────────
class _LoadingEnergySection extends StatelessWidget {
  const _LoadingEnergySection();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 48),
      child: Center(child: CircularProgressIndicator()),
    );
  }
}

class _ErrorEnergySection extends StatelessWidget {
  const _ErrorEnergySection({required this.error, required this.onRetry});

  final String error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return DashboardSurface(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: DashboardPalette.error,
            size: 40,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Lỗi tải dữ liệu năng lượng',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Text(
            error,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Thử lại'),
          ),
        ],
      ),
    );
  }
}
