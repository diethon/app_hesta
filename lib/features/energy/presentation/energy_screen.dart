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
import '../../devices/presentation/widgets/device_artwork.dart';
import '../../home/data/home_providers.dart';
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final selectedPeriod = ref.watch(selectedEnergyPeriodProvider);
    final analyticsAsync = ref.watch(energyAnalyticsProvider);
    final isOverview = _tab == _EnergyTab.overview;
    final monthlyKwh = selectedPeriod == '30D'
        ? analyticsAsync.valueOrNull?.summary.totalKwh
        : ref.watch(_monthlyUsageProvider).valueOrNull;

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
              toolbarHeight: 68,
              title: const Text('Tiêu thụ điện năng'),
              foregroundColor: DashboardPalette.ink,
              actions: [
                IconButton(
                  icon: const Icon(Icons.notifications_outlined),
                  tooltip: l10n.notifications,
                  onPressed: () => context.go('/profile/notifications'),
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
                      onOpenDevices: () => context.go('/rooms'),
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
                          data: data,
                          monthlyKwh: monthlyKwh,
                          barAnim: _barAnim,
                        ),
                      ),
                    ),
                    if (_openedProtection)
                      Visibility(
                        key: const ValueKey(_EnergyTab.protection),
                        visible: !isOverview,
                        maintainState: true,
                        child: _DemandResponseSection(
                          key: ValueKey(ref.watch(currentHomeIdProvider)),
                        ),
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
    final tools = Wrap(
      alignment: WrapAlignment.end,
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
              Expanded(child: tools),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            tabs,
            const SizedBox(height: AppSpacing.sm),
            tools,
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
    required this.monthlyKwh,
    required this.barAnim,
  });

  final EnergyAnalyticsModel data;
  final double? monthlyKwh;
  final Animation<double> barAnim;

  @override
  Widget build(BuildContext context) {
    final summary = data.summary;

    final billingKwh = monthlyKwh ?? summary.totalKwh;
    final split = computeEvnCostSplit(billingKwh);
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
            ? '${isReduced ? '▼' : '▲'} ${comparisonPercent.abs().toStringAsFixed(1)}%'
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
        return Column(
          spacing: AppSpacing.lg,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.md,
              children: [
                for (final card in cards)
                  SizedBox(width: cardWidth, child: card),
              ],
            ),
            _EnergySectionPair(
              wide: wide,
              leadingFlex: 8,
              first: _EnergyChartCard(
                timeSeries: points,
                period: summary.period,
              ),
              second: _EvnTierLadderCard(
                totalKwh: billingKwh,
                split: split,
                isMonthly: monthlyKwh != null,
              ),
            ),
            _EnergySectionPair(
              wide: wide,
              leadingFlex: 7,
              first: _TopConsumersBreakdownCard(
                breakdown: data.breakdown,
                animation: barAnim,
              ),
              second: _RoomEnergyCard(
                breakdown: data.breakdown,
                totalKwh: summary.totalKwh,
              ),
            ),
            _EnergySavingsTipCard(
              data: data,
              currentTier: split.computedTier,
              billingKwh: billingKwh,
            ),
          ],
        );
      },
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
class _EvnTierLadderCard extends StatefulWidget {
  const _EvnTierLadderCard({
    required this.totalKwh,
    required this.split,
    required this.isMonthly,
  });

  final double totalKwh;
  final EvnCostSplitResult split;
  final bool isMonthly;

  @override
  State<_EvnTierLadderCard> createState() => _EvnTierLadderCardState();
}

class _EvnTierLadderCardState extends State<_EvnTierLadderCard> {
  bool _expanded = false;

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
    final split = widget.split;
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
                '${widget.isMonthly ? 'Tích lũy tháng này' : 'Tích lũy trong kỳ đã chọn'}: '
                '${formatKwh(widget.totalKwh)} kWh',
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

          // Expandable detail button
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      _expanded
                          ? 'Thu gọn bảng giá'
                          : 'Xem chi tiết 6 bậc tính giá',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: accent,
                    size: 18,
                  ),
                ],
              ),
            ),
          ),

          if (_expanded) ...[
            const Divider(
              height: AppSpacing.lg,
              color: DashboardPalette.border,
            ),
            ...split.tierCosts.map((tier) {
              final isCurrent = tier.tier == currentTier;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 52,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? tierColor.withValues(alpha: 0.14)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(
                        tier.label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: isCurrent
                              ? FontWeight.w800
                              : FontWeight.w500,
                          color: isCurrent ? tierColor : null,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        '${tier.rangeLabel} (${tier.pricePerKwh.round()} đ)',
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.65,
                          ),
                        ),
                      ),
                    ),
                    Text(
                      '${formatKwh(tier.kwhInTier)} kWh',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    SizedBox(
                      width: 72,
                      child: Text(
                        formatVnd(tier.costVnd),
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: isCurrent
                              ? FontWeight.w800
                              : FontWeight.w500,
                          color: isCurrent ? tierColor : null,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: AppSpacing.xs),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Thuế GTGT (VAT 8%):',
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                ),
                Text(
                  formatVnd(split.vatVnd),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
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

// ─────────────────────────────────────────────────────────────────────
// Interactive Energy Chart Card
// ─────────────────────────────────────────────────────────────────────
class _EnergyChartCard extends StatelessWidget {
  const _EnergyChartCard({required this.timeSeries, required this.period});

  final List<EnergyTimeSeriesPointModel> timeSeries;
  final String period;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = switch (period) {
      '24H' => 'Biểu đồ tiêu thụ 24 giờ',
      '7D' => 'Biểu đồ tiêu thụ 7 ngày',
      _ => 'Biểu đồ tiêu thụ tháng này',
    };

    EnergyTimeSeriesPointModel? peak;
    if (timeSeries.isNotEmpty) {
      peak = timeSeries.reduce((a, b) => a.kwh > b.kwh ? a : b);
    }

    return DashboardSurface(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (peak != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm + 2,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: DashboardPalette.warningSoft,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    'Đỉnh: ${formatKwh(peak.kwh)} kWh',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: DashboardPalette.warning,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            height: 180,
            child: timeSeries.isEmpty
                ? const Center(child: Text('Không có dữ liệu chuỗi thời gian'))
                : CustomPaint(
                    size: const Size(double.infinity, 180),
                    painter: _TimeSeriesChartPainter(
                      points: timeSeries,
                      lineColor: DashboardPalette.accent,
                      gridColor: DashboardPalette.border,
                      peakColor: DashboardPalette.accent,
                    ),
                  ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children:
                (timeSeries.length <= 7
                        ? timeSeries
                        : [
                            for (int i = 0; i < 6; i++)
                              timeSeries[((i * (timeSeries.length - 1)) / 5)
                                  .round()],
                          ])
                    .map(
                      (pt) => Flexible(
                        child: Text(
                          pt.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 10,
                            color: DashboardPalette.muted,
                          ),
                        ),
                      ),
                    )
                    .toList(),
          ),
        ],
      ),
    );
  }
}

class _TimeSeriesChartPainter extends CustomPainter {
  _TimeSeriesChartPainter({
    required this.points,
    required this.lineColor,
    required this.gridColor,
    required this.peakColor,
  });

  final List<EnergyTimeSeriesPointModel> points;
  final Color lineColor;
  final Color gridColor;
  final Color peakColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) {
      return;
    }

    final w = size.width;
    final h = size.height;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    for (final yRatio in [0.25, 0.5, 0.75]) {
      canvas.drawLine(Offset(0, h * yRatio), Offset(w, h * yRatio), gridPaint);
    }

    final maxVal = points
        .map((e) => e.kwh)
        .reduce((a, b) => a > b ? a : b)
        .clamp(1.0, double.infinity);

    final n = points.length;
    final pixelPoints = <Offset>[];

    for (var i = 0; i < n; i++) {
      final x = n == 1 ? w / 2 : (i / (n - 1)) * w;
      final y = h - (points[i].kwh / (maxVal * 1.15)) * h;
      pixelPoints.add(Offset(x, y.clamp(10.0, h - 5.0)));
    }

    final path = Path()..moveTo(pixelPoints.first.dx, pixelPoints.first.dy);
    for (var i = 1; i < pixelPoints.length; i++) {
      final p0 = pixelPoints[i - 1];
      final p1 = pixelPoints[i];
      final cp1 = Offset(p0.dx + (p1.dx - p0.dx) / 2, p0.dy);
      final cp2 = Offset(p0.dx + (p1.dx - p0.dx) / 2, p1.dy);
      path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, p1.dx, p1.dy);
    }

    final areaPath = Path.from(path)
      ..lineTo(pixelPoints.last.dx, h)
      ..lineTo(pixelPoints.first.dx, h)
      ..close();

    final gradPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withValues(alpha: 0.25),
          lineColor.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(areaPath, gradPaint);

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);

    int peakIndex = 0;
    double highestKwh = 0;
    for (var i = 0; i < points.length; i++) {
      if (points[i].kwh > highestKwh) {
        highestKwh = points[i].kwh;
        peakIndex = i;
      }
    }
    final peakPoint = pixelPoints[peakIndex];
    canvas.drawCircle(peakPoint, 5, Paint()..color = peakColor);
    canvas.drawCircle(peakPoint, 2, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_TimeSeriesChartPainter old) =>
      old.points != points ||
      old.lineColor != lineColor ||
      old.gridColor != gridColor ||
      old.peakColor != peakColor;
}

// ─────────────────────────────────────────────────────────────────────
// Top Consumers Breakdown Card
// ─────────────────────────────────────────────────────────────────────
class _TopConsumersBreakdownCard extends StatefulWidget {
  const _TopConsumersBreakdownCard({
    required this.breakdown,
    required this.animation,
  });

  final List<DeviceEnergyBreakdownModel> breakdown;
  final Animation<double> animation;

  @override
  State<_TopConsumersBreakdownCard> createState() =>
      _TopConsumersBreakdownCardState();
}

class _TopConsumersBreakdownCardState
    extends State<_TopConsumersBreakdownCard> {
  bool _showZeroDevices = false;

  static const colors = [
    DashboardPalette.accent,
    DashboardPalette.warning,
    DashboardPalette.positive,
    Color(0xFF0E7490),
    Color(0xFF475569),
  ];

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

    return DashboardSurface(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Theo thiết bị',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                '${active.length} thiết bị tiêu thụ',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: DashboardPalette.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (shares.isNotEmpty)
            Center(
              child: SizedBox.square(
                dimension: 132,
                child: CustomPaint(
                  painter: _DeviceSharePainter(shares, measured),
                  child: Center(
                    child: Text(
                      '${formatKwh(measured)}\nkWh',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            )
          else
            Text(
              'Chưa có thiết bị ghi nhận điện năng.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: DashboardPalette.muted,
              ),
            ),
          if (zeroCount > 0)
            TextButton(
              onPressed: () =>
                  setState(() => _showZeroDevices = !_showZeroDevices),
              child: Text(
                _showZeroDevices
                    ? 'Ẩn thiết bị không tiêu thụ'
                    : 'Hiện $zeroCount thiết bị không tiêu thụ',
              ),
            ),
          if (visible.isNotEmpty) const SizedBox(height: AppSpacing.md),
          ...visible.asMap().entries.map((entry) {
            final idx = entry.key;
            final item = entry.value;
            final color = colors[idx % colors.length];

            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: DashboardPalette.tint,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: DeviceArtwork(
                          deviceType: item.deviceType,
                          name: item.deviceName,
                          size: 44,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.deviceName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              [
                                if (item.roomName.isNotEmpty) item.roomName,
                                '${item.wattage.round()} W',
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: DashboardPalette.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${formatKwh(item.kwh)} kWh',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                          Text(
                            formatVnd(item.costVnd),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: DashboardPalette.muted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  AnimatedBuilder(
                    animation: widget.animation,
                    builder: (context, _) => ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      child: LinearProgressIndicator(
                        value:
                            (item.percentage / 100).clamp(0.0, 1.0) *
                            widget.animation.value,
                        minHeight: 4,
                        backgroundColor: DashboardPalette.border,
                        valueColor: AlwaysStoppedAnimation<Color>(color),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _DeviceSharePainter extends CustomPainter {
  const _DeviceSharePainter(this.shares, this.total);

  final List<double> shares;
  final double total;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = (Offset.zero & size).deflate(10);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16;
    var start = -math.pi / 2;
    for (final (index, share) in shares.indexed) {
      final sweep = share / total * 2 * math.pi;
      final colors = _TopConsumersBreakdownCardState.colors;
      paint.color = colors[index % colors.length];
      canvas.drawArc(ring, start, sweep, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DeviceSharePainter oldDelegate) =>
      oldDelegate.shares != shares || oldDelegate.total != total;
}

class _RoomEnergyCard extends StatelessWidget {
  const _RoomEnergyCard({required this.breakdown, required this.totalKwh});

  final List<DeviceEnergyBreakdownModel> breakdown;
  final double totalKwh;

  @override
  Widget build(BuildContext context) {
    final rooms = <String, (double kwh, double cost)>{};
    for (final device in breakdown) {
      if (device.kwh <= 0) continue;
      final name = device.roomName.trim();
      final room = name.isEmpty ? 'Chưa gán phòng' : name;
      final (kwh, cost) = rooms[room] ?? (0.0, 0.0);
      rooms[room] = (kwh + device.kwh, cost + device.costVnd);
    }
    final sorted = rooms.entries.toList()
      ..sort((a, b) => b.value.$1.compareTo(a.value.$1));
    final text = Theme.of(context).textTheme;

    return DashboardSurface(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Theo phòng',
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (sorted.isEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            const Text('Chưa có dữ liệu tiêu thụ điện theo từng khu vực.'),
          ],
          for (final room in sorted) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                const Icon(
                  Icons.meeting_room_outlined,
                  color: DashboardPalette.accent,
                  size: 18,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    room.key,
                    style: text.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('${formatKwh(room.value.$1)} kWh'),
                    Text(
                      formatVnd(room.value.$2),
                      style: text.bodySmall?.copyWith(
                        color: DashboardPalette.muted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (totalKwh > 0) ...[
              const SizedBox(height: AppSpacing.xs),
              LinearProgressIndicator(
                value: (room.value.$1 / totalKwh).clamp(0.0, 1.0),
                borderRadius: BorderRadius.circular(AppRadius.pill),
                minHeight: 4,
                color: DashboardPalette.accent,
                backgroundColor: DashboardPalette.border,
              ),
            ],
          ],
        ],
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
    if (_initialized || settings == null) {
      return;
    }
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
      ref.invalidate(demandResponseSettingsProvider);
      if (mounted) {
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
    _syncFromSettings(settingsAsync.valueOrNull);

    final isOverload =
        _evaluation != null && _evaluation!.totalCurrentWatts > _thresholdWatts;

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
                onChanged: (val) => setState(() => _enabled = val),
              ),
            ],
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
            onChanged: (val) => setState(() => _thresholdWatts = val),
          ),
          const SizedBox(height: AppSpacing.sm + 4),

          // Mức khuyên dùng nhanh
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs + 2,
            children: [
              for (final preset in <(String, double)>[
                ('3.0 kW', 3000),
                ('4.0 kW', 4000),
                ('6.0 kW', 6000),
              ])
                ChoiceChip(
                  label: Text(preset.$1),
                  selected: (_thresholdWatts - preset.$2).abs() < 50,
                  onSelected: (_) {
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
            onSelectionChanged: (selection) =>
                setState(() => _mode = selection.single),
          ),
          const SizedBox(height: AppSpacing.sm + 4),

          // 4 tầng ưu tiên
          Wrap(
            spacing: AppSpacing.xs + 2,
            runSpacing: AppSpacing.xs + 2,
            children: [
              _DrPriorityBadge(label: '1. Khẩn cấp (Cấm ngắt)', color: danger),
              _DrPriorityBadge(label: '2. Cốt lõi (24/7)', color: accent),
              const _DrPriorityBadge(
                label: '3. Tiện nghi (Đợt 2)',
                color: DashboardPalette.warning,
              ),
              const _DrPriorityBadge(
                label: '4. Phụ trợ (Ngắt trước)',
                color: DashboardPalette.muted,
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
                  onPressed: _isSaving ? null : _saveSettings,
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
                  onPressed: _isEvaluating ? null : () => _evaluatePeak(),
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
                  onPressed: _isEvaluating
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
                  onPressed: _isEvaluating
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
  const _EnergySavingsTipCard({
    required this.data,
    required this.currentTier,
    required this.billingKwh,
  });

  final EnergyAnalyticsModel data;
  final int currentTier;
  final double billingKwh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sorted = [...data.breakdown]..sort((a, b) => b.kwh.compareTo(a.kwh));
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
    final tips = <({String label, String description, double saving, bool automation})>[
      if (ac != null)
        (
          label: 'Tăng nhiệt độ cài đặt 1–2°C',
          description:
              '${ac.deviceName} đã tiêu thụ ${formatKwh(ac.kwh)} kWh. Có thể đặt ở mức 26–27°C và dùng thêm quạt.',
          saving: ac.costVnd * 0.06,
          automation: false,
        ),
      if (running != null)
        (
          label: 'Đặt lịch tắt thiết bị chạy nền',
          description:
              '${running.deviceName} chạy khoảng ${formatKwh(running.totalOnHours / days)} giờ/ngày. Hãy đặt lịch tắt khi vắng nhà hoặc ban đêm.',
          saving: running.costVnd * 0.20,
          automation: true,
        ),
      if (lights != null)
        (
          label: 'Giảm độ sáng hoặc dùng cảm biến',
          description:
              '${lights.deviceName} đã tiêu thụ ${formatKwh(lights.kwh)} kWh. Thử giảm độ sáng hoặc bật chế độ tự tắt.',
          saving: lights.costVnd * 0.15,
          automation: false,
        ),
      if (previousTier != null && reduction > 0)
        (
          label: 'Mục tiêu hạ về Bậc ${previousTier.tier} EVN',
          description:
              'Giảm khoảng ${formatKwh(reduction)} kWh để tránh mức giá của Bậc $currentTier trong chu kỳ.',
          saving:
              reduction *
              (evnTiers[currentTier - 1].pricePerKwh -
                  previousTier.pricePerKwh) *
              (1 + vatRate),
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
          const SizedBox(height: AppSpacing.md),
          if (tips.isEmpty)
            const Text('Chưa có gợi ý dựa trên mức tiêu thụ của thiết bị.')
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final single = tips.length == 1 || constraints.maxWidth < 560;
                final width = single
                    ? constraints.maxWidth
                    : (constraints.maxWidth - AppSpacing.md) / 2;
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
                                Text(
                                  tip.label,
                                  style: theme.textTheme.labelLarge,
                                ),
                                Text(
                                  tip.description,
                                  style: theme.textTheme.bodySmall,
                                ),
                                Text(
                                  'Ước tính tiết kiệm ${formatVnd(tip.saving)}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: DashboardPalette.positive,
                                  ),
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
