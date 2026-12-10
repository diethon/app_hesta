import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/localization/l10n_extensions.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/network/network_client.dart';
import '../../../../core/widgets/glass/glass.dart';
import '../../../energy/data/models/energy_models.dart';
import '../../../home/data/home_providers.dart';
import '../../domain/device.dart';

final deviceDetailEnergyProvider = FutureProvider.autoDispose
    .family<
      DeviceEnergyBreakdownModel?,
      ({String deviceId, int days, double? wattage})
    >((ref, query) async {
      final client = ref.watch(cloudApiClientProvider);
      final cancelToken = CancelToken();
      ref.onDispose(cancelToken.cancel);
      final response = await client.get<Map<String, dynamic>>(
        '/api/v1/devices/${Uri.encodeComponent(query.deviceId)}/energy',
        queryParameters: {'period': '${query.days}D'},
        cancelToken: cancelToken,
      );
      final data = response.data?['result'];
      if (data == null) return null;
      if (data is! Map<String, dynamic> ||
          data['kwh'] is! num ||
          data['costVnd'] is! num ||
          data['totalOnHours'] is! num) {
        throw const FormatException('Invalid device energy data');
      }
      return DeviceEnergyBreakdownModel.fromJson(data);
    });

final _homeEnergyTotalProvider = FutureProvider.autoDispose
    .family<double?, ({String homeId, int days, double? wattage})>((
      ref,
      query,
    ) async {
      final client = ref.watch(cloudApiClientProvider);
      final cancelToken = CancelToken();
      ref.onDispose(cancelToken.cancel);
      final response = await client.get<Map<String, dynamic>>(
        '/api/v1/homes/${Uri.encodeComponent(query.homeId)}/energy',
        queryParameters: {'period': '${query.days}D'},
        cancelToken: cancelToken,
      );
      final data = response.data?['result'];
      final summary = data is Map ? data['summary'] : null;
      final total = summary is Map ? summary['totalKwh'] : null;
      return total is num && total.isFinite && total >= 0
          ? total.toDouble()
          : null;
    });

class DeviceDetailEnergy extends ConsumerStatefulWidget {
  const DeviceDetailEnergy({
    required this.device,
    required this.onEditWattage,
    super.key,
  });

  final Device device;
  final VoidCallback onEditWattage;

  @override
  ConsumerState<DeviceDetailEnergy> createState() => _DeviceDetailEnergyState();
}

class _DeviceDetailEnergyState extends ConsumerState<DeviceDetailEnergy> {
  int _days = 30;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    final isVietnamese = locale.languageCode == 'vi';
    final periodLabel = isVietnamese ? '$_days ngày' : '$_days days';
    final provider = deviceDetailEnergyProvider((
      deviceId: widget.device.id,
      days: _days,
      wattage: widget.device.energyWatts,
    ));
    final energy = ref.watch(provider);
    final homeId = ref.watch(currentHomeIdProvider);
    final homeTotal = homeId == null
        ? null
        : ref
              .watch(
                _homeEnergyTotalProvider((
                  homeId: homeId,
                  days: _days,
                  wattage: widget.device.energyWatts,
                )),
              )
              .valueOrNull;

    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Icon(Icons.bolt_rounded, size: 20),
              Text(l10n.energyUsage, style: theme.textTheme.titleMedium),
              SegmentedButton<int>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: 7,
                    label: Text(isVietnamese ? '7 ngày' : '7 days'),
                  ),
                  ButtonSegment(
                    value: 30,
                    label: Text(isVietnamese ? '30 ngày' : '30 days'),
                  ),
                ],
                selected: {_days},
                onSelectionChanged: (selected) {
                  setState(() => _days = selected.single);
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (widget.device.status != DeviceStatus.online) ...[
            Text(l10n.deviceOffline, style: theme.textTheme.bodySmall),
            const SizedBox(height: AppSpacing.sm),
          ],
          energy.when(
            loading: () =>
                LinearProgressIndicator(semanticsLabel: l10n.loading),
            error: (_, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isVietnamese
                      ? 'Không tải được số liệu năng lượng.'
                      : 'Could not load energy data.',
                  style: TextStyle(color: colors.error),
                ),
                TextButton(
                  onPressed: () => ref.invalidate(provider),
                  child: Text(l10n.retry),
                ),
              ],
            ),
            data: (data) {
              if (data == null) return Text(l10n.emptyTitle);
              final decimal = NumberFormat.decimalPattern(locale.toString())
                ..maximumFractionDigits = 1;
              final daily = NumberFormat.decimalPattern(locale.toString())
                ..maximumFractionDigits = 2;
              final cost = NumberFormat.decimalPattern(locale.toString());
              final share = homeTotal == null
                  ? null
                  : homeTotal > 0
                  ? (data.kwh / homeTotal * 100).clamp(0.0, 100.0)
                  : data.kwh == 0
                  ? 0.0
                  : null;
              final shareLabel = share == null
                  ? '—'
                  : '${decimal.format(share)}%';
              final metrics = [
                (
                  label: isVietnamese
                      ? 'Tiêu thụ ($periodLabel)'
                      : 'Consumption ($periodLabel)',
                  value: '${decimal.format(data.kwh)} kWh',
                ),
                (
                  label: isVietnamese ? 'Ước tính tiền' : 'Estimated cost',
                  value: '${cost.format(data.costVnd)} ₫',
                ),
                (
                  label: isVietnamese ? 'Công suất định mức' : 'Rated wattage',
                  value:
                      '${decimal.format(widget.device.energyWatts ?? data.wattage)} W',
                ),
              ];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns =
                          constraints.maxWidth >= 280 &&
                              MediaQuery.textScalerOf(context).scale(14) <= 18
                          ? 3
                          : 2;
                      final width =
                          (constraints.maxWidth -
                              (columns - 1) * AppSpacing.sm) /
                          columns;
                      return Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.md,
                        children: [
                          for (final metric in metrics)
                            SizedBox(
                              width: width,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    metric.label,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    metric.value,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.sm + 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            isVietnamese
                                ? 'Tỷ trọng điện toàn nhà ($periodLabel) · $shareLabel'
                                : 'Share of home energy ($periodLabel) · $shareLabel',
                            style: theme.textTheme.labelMedium,
                          ),
                          if (share != null) ...[
                            const SizedBox(height: AppSpacing.sm),
                            LinearProgressIndicator(
                              value: share / 100,
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.xs,
                            children: [
                              Text(
                                isVietnamese
                                    ? 'Thời gian bật: ${decimal.format(data.totalOnHours)} giờ'
                                    : 'Time on: ${decimal.format(data.totalOnHours)} h',
                              ),
                              Text(
                                isVietnamese
                                    ? 'TB ngày: ${daily.format(data.kwh / _days)} kWh/ngày'
                                    : 'Daily avg: ${daily.format(data.kwh / _days)} kWh/day',
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.sm + 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Text(
                                isVietnamese
                                    ? 'Công suất định mức'
                                    : 'Rated wattage',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      (widget.device.energyWatts != null &&
                                          widget.device.energyWatts! > 0)
                                      ? colors.primaryContainer
                                      : colors.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                ),
                                child: Text(
                                  (widget.device.energyWatts != null &&
                                          widget.device.energyWatts! > 0)
                                      ? (isVietnamese ? 'Tùy chỉnh' : 'Custom')
                                      : (isVietnamese ? 'Mặc định' : 'Default'),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isVietnamese
                                ? '${decimal.format(data.wattage)} W · Dùng tính kWh & tiền điện EVN'
                                : '${decimal.format(data.wattage)} W · Used for kWh & EVN billing',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: widget.onEditWattage,
                              icon: const Icon(Icons.edit_outlined, size: 16),
                              label: Text(
                                isVietnamese
                                    ? 'Sửa công suất định mức'
                                    : 'Edit rated wattage',
                              ),
                            ),
                          ),
                        ],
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
