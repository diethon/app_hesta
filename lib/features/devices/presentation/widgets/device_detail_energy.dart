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
import '../../domain/device.dart';

final _deviceEnergyProvider = FutureProvider.autoDispose
    .family<DeviceEnergyBreakdownModel?, ({String deviceId, int days})>((
      ref,
      query,
    ) async {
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

class DeviceDetailEnergy extends ConsumerStatefulWidget {
  const DeviceDetailEnergy({required this.device, super.key});

  final Device device;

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
    final provider = _deviceEnergyProvider((
      deviceId: widget.device.id,
      days: _days,
    ));
    final energy = ref.watch(provider);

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
              Text(l10n.energyUsage, style: theme.textTheme.titleSmall),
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
              final cost = NumberFormat.decimalPattern(locale.toString());
              final metrics = [
                (
                  label: isVietnamese ? 'Tiêu thụ' : 'Consumption',
                  value: '${decimal.format(data.kwh)} kWh',
                ),
                (
                  label: isVietnamese ? 'Ước tính tiền' : 'Estimated cost',
                  value: '${cost.format(data.costVnd)} ₫',
                ),
                (
                  label: isVietnamese ? 'Thời gian bật' : 'Time on',
                  value:
                      '${decimal.format(data.totalOnHours)} ${isVietnamese ? 'giờ' : 'h'}',
                ),
              ];
              return LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 360 ? 3 : 2;
                  final width =
                      (constraints.maxWidth - (columns - 1) * AppSpacing.sm) /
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
                                style: theme.textTheme.titleMedium,
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}
