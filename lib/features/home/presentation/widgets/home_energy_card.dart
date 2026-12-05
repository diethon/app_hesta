import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/dashboard_theme.dart';
import '../../../devices/presentation/widgets/device_artwork.dart';
import '../../../energy/data/energy_providers.dart';
import '../../../energy/data/models/energy_models.dart';
import '../../data/home_providers.dart';

/// Điện năng theo kỳ trên Home — tách riêng khỏi `selectedEnergyPeriodProvider`
/// để đổi Ngày/Tuần/Tháng ở đây không làm đổi màn Năng lượng.
final homeEnergyProvider = FutureProvider.autoDispose
    .family<EnergyAnalyticsModel, String>((ref, period) {
      final homeId = ref.watch(currentHomeIdProvider);
      return ref
          .watch(energyRepositoryProvider)
          .getHomeEnergyAnalytics(homeId: homeId, period: period);
    });

enum _Segment {
  day('24H', 'Ngày', 'hôm qua'),
  week('7D', 'Tuần', 'tuần trước'),
  month('30D', 'Tháng', 'tháng trước');

  const _Segment(this.period, this.label, this.compareTo);

  final String period;
  final String label;
  final String compareTo;
}

class _Bar {
  _Bar(this.label, this.detail, {this.kwh = 0, this.cost = 0});

  final String label;
  final String detail;
  double kwh;
  double cost;
}

const _weekdays = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

/// Gom chuỗi thời gian thành các cột giống `HomeEnergyWidget` trên web:
/// ngày → 6 khung 4 giờ, tuần → 7 ngày, tháng → theo tuần.
List<_Bar> _buildBars(_Segment seg, List<EnergyTimeSeriesPointModel> pts) {
  if (pts.isEmpty) return [];
  switch (seg) {
    case _Segment.week:
      final slice = pts.length > 7 ? pts.sublist(pts.length - 7) : pts;
      return [
        for (final (i, p) in slice.indexed)
          () {
            final t = DateTime.tryParse(p.timestamp)?.toLocal();
            final wd = t == null ? _weekdays[i % 7] : _weekdays[t.weekday - 1];
            return _Bar(
              wd,
              p.label.isNotEmpty && p.label != wd ? '$wd (${p.label})' : wd,
              kwh: p.kwh,
              cost: p.costVnd,
            );
          }(),
      ];
    case _Segment.day:
      if (pts.length <= 7) {
        return [
          for (final (i, p) in pts.indexed)
            _Bar(
              p.label.isEmpty ? '${i * 4}h' : p.label,
              p.label,
              kwh: p.kwh,
              cost: p.costVnd,
            ),
        ];
      }
      final buckets = [
        for (var b = 0; b < 6; b++)
          _Bar(
            '${(b * 4).toString().padLeft(2, '0')}h',
            'Khung ${(b * 4).toString().padLeft(2, '0')}:00–'
                '${(b * 4 + 3).toString().padLeft(2, '0')}:59',
          ),
      ];
      for (final (i, p) in pts.indexed) {
        final t = DateTime.tryParse(p.timestamp)?.toLocal();
        final b = t != null
            ? (t.hour ~/ 4).clamp(0, 5)
            : ((i / pts.length) * 6).floor().clamp(0, 5);
        buckets[b]
          ..kwh += p.kwh
          ..cost += p.costVnd;
      }
      return buckets;
    case _Segment.month:
      if (pts.length <= 10) {
        return [
          for (final (i, p) in pts.indexed)
            _Bar(
              p.label.isEmpty ? '${i + 1}' : p.label,
              'Ngày ${p.label.isEmpty ? i + 1 : p.label}',
              kwh: p.kwh,
              cost: p.costVnd,
            ),
        ];
      }
      final weeks = <_Bar>[];
      for (var w = 0; w * 7 < pts.length; w++) {
        final chunk = pts.sublist(w * 7, ((w + 1) * 7).clamp(0, pts.length));
        weeks.add(
          _Bar(
            'Tuần ${w + 1}',
            'Tuần ${w + 1} (${chunk.first.label} – ${chunk.last.label})',
            kwh: chunk.fold(0.0, (a, p) => a + p.kwh),
            cost: chunk.fold(0.0, (a, p) => a + p.costVnd),
          ),
        );
      }
      return weeks;
  }
}

/// Thẻ "Điện năng" trên Home — tổng kWh, tiền điện ước tính, biểu đồ cột và
/// các thiết bị tiêu thụ nhiều nhất (giống web).
class HomeEnergyCard extends ConsumerStatefulWidget {
  const HomeEnergyCard({super.key});

  @override
  ConsumerState<HomeEnergyCard> createState() => _HomeEnergyCardState();
}

class _HomeEnergyCardState extends ConsumerState<HomeEnergyCard> {
  _Segment _seg = _Segment.week;
  int? _selected;

  static final _vnd = NumberFormat.decimalPattern('vi');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const muted = DashboardPalette.muted;
    final data = ref.watch(homeEnergyProvider(_seg.period));
    final analytics = data.valueOrNull;
    final summary = analytics?.summary;
    final bars = _buildBars(_seg, analytics?.timeSeries ?? const []);
    final sel = bars.isEmpty
        ? null
        : (_selected != null && _selected! < bars.length
              ? _selected!
              : bars.length - 1);
    final comparison = summary?.comparisonLastPeriodPercent ?? 0;

    final header = Row(
      children: [
        const Icon(Icons.bolt_rounded, color: DashboardPalette.accent),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            'Điện năng',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: DashboardPalette.ink,
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.arrow_outward_rounded),
          tooltip: 'Xem chi tiết năng lượng',
          color: DashboardPalette.accent,
          onPressed: () => context.go('/energy'),
        ),
      ],
    );

    final value = Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text.rich(
          TextSpan(
            text: (summary?.totalKwh ?? 0).toStringAsFixed(1),
            children: [
              TextSpan(
                text: ' kWh',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: DashboardPalette.accent,
                ),
              ),
            ],
          ),
          style: theme.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: DashboardPalette.ink,
          ),
        ),
        Text(
          '≈ ${_vnd.format((summary?.estimatedCostVnd ?? 0).round())} đ',
          style: theme.textTheme.titleSmall?.copyWith(
            color: DashboardPalette.positive,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );

    final delta = comparison != 0
        ? Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text:
                      '${comparison < 0 ? '↓' : '↑'} '
                      '${comparison.abs().toStringAsFixed(1)}% ',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: comparison < 0
                        ? AppColors.auroraMintOnLight
                        : AppColors.auroraError,
                  ),
                ),
                TextSpan(text: 'so với ${_seg.compareTo}'),
              ],
            ),
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          )
        : Text(
            '${summary?.activeDeviceCount ?? 0} thiết bị đang tiêu thụ điện',
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          );

    final selectedInfo = sel == null
        ? const SizedBox.shrink()
        : Container(
            margin: const EdgeInsets.only(top: AppSpacing.sm),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: DashboardPalette.accentSoft,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                Text(
                  bars[sel].detail,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: DashboardPalette.accent,
                  ),
                ),
                Text(
                  '${bars[sel].kwh.toStringAsFixed(2)} kWh · '
                  '${_vnd.format(bars[sel].cost.round())} đ',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: DashboardPalette.accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          );

    final chart = SizedBox(
      height: 170,
      child: data.isLoading && analytics == null
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : bars.isEmpty
          ? Center(
              child: Text(
                'Chưa có dữ liệu tiêu thụ điện',
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            )
          : _BarChart(
              bars: bars,
              selected: sel,
              onSelect: (i) => setState(() => _selected = i),
            ),
    );

    final segments = SegmentedButton<_Segment>(
      showSelectedIcon: false,
      segments: [
        for (final segment in _Segment.values)
          ButtonSegment(value: segment, label: Text(segment.label)),
      ],
      selected: {_seg},
      onSelectionChanged: (selection) => setState(() {
        _seg = selection.single;
        _selected = null;
      }),
    );

    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: AppSpacing.sm),
        value,
        delta,
        selectedInfo,
        const SizedBox(height: AppSpacing.md),
        chart,
        const SizedBox(height: AppSpacing.md),
        segments,
      ],
    );

    final top = [...?analytics?.breakdown]
      ..sort((a, b) => b.kwh.compareTo(a.kwh));
    final breakdown = _TopConsumers(items: top.take(5).toList());

    return DashboardSurface(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: LayoutBuilder(
        builder: (context, c) {
          if (c.maxWidth < 640) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                main,
                if (top.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.lg),
                  breakdown,
                ],
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: main),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                flex: 2,
                child: Container(
                  padding: const EdgeInsets.only(left: AppSpacing.lg),
                  decoration: BoxDecoration(
                    border: Border(
                      left: const BorderSide(color: DashboardPalette.border),
                    ),
                  ),
                  child: breakdown,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BarChart extends StatelessWidget {
  const _BarChart({
    required this.bars,
    required this.selected,
    required this.onSelect,
  });

  final List<_Bar> bars;
  final int? selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxKwh = bars.fold(0.1, (m, b) => b.kwh > m ? b.kwh : m);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, b) in bars.indexed)
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              onTap: () => onSelect(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Column(
                  children: [
                    Text(
                      b.kwh.toStringAsFixed(1),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: i == selected
                            ? DashboardPalette.accent
                            : DashboardPalette.muted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: (b.kwh / maxKwh).clamp(0.08, 1.0),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            constraints: const BoxConstraints(maxWidth: 44),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: i == selected
                                    ? const [
                                        DashboardPalette.highlight,
                                        DashboardPalette.highlightText,
                                      ]
                                    : [
                                        DashboardPalette.highlight.withValues(
                                          alpha: 0.38,
                                        ),
                                        DashboardPalette.highlight.withValues(
                                          alpha: 0.16,
                                        ),
                                      ],
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      b.label,
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: i == selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: i == selected
                            ? DashboardPalette.accent
                            : DashboardPalette.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _TopConsumers extends StatelessWidget {
  const _TopConsumers({required this.items});

  final List<DeviceEnergyBreakdownModel> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const muted = DashboardPalette.muted;
    final maxKwh = items.fold(0.01, (m, d) => d.kwh > m ? d.kwh : m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tiêu thụ nhiều nhất',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: DashboardPalette.ink,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (items.isEmpty)
          Text(
            'Chưa có thiết bị nào ghi nhận điện năng.',
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
        for (final d in items)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    DeviceArtwork(
                      deviceType: d.deviceType,
                      name: d.deviceName,
                      size: 42,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            d.deviceName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: DashboardPalette.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            [
                              if (d.roomName.isNotEmpty) d.roomName,
                              '${d.percentage.toStringAsFixed(0)}%',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      '${d.kwh.toStringAsFixed(2)} kWh',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: DashboardPalette.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (d.kwh / maxKwh).clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: DashboardPalette.tint,
                    color: DashboardPalette.accent,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
