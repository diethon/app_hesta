import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/localization/l10n_extensions.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../domain/device.dart';
import '../device_visuals.dart';
import 'device_artwork.dart';

class DeviceDetailHeader extends StatelessWidget {
  const DeviceDetailHeader({
    required this.device,
    required this.roomName,
    required this.onClose,
    required this.onEdit,
    required this.onToggleFavorite,
    required this.onAssistant,
    required this.onReport,
    super.key,
  });

  final Device device;
  final String roomName;
  final VoidCallback onClose;
  final VoidCallback onEdit;
  final VoidCallback onToggleFavorite;
  final VoidCallback onAssistant;
  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    final vi = Localizations.localeOf(context).languageCode == 'vi';
    final online = device.status == DeviceStatus.online;
    final favoriteIcon = device.isFavorite ? Icons.star : Icons.star_border;
    final favoriteLabel = device.isFavorite
        ? (vi ? 'Bỏ yêu thích' : 'Remove favorite')
        : (vi ? 'Thêm vào yêu thích' : 'Add to favorites');
    final assistantLabel = vi ? 'Trợ lý chẩn đoán' : 'Diagnostic assistant';
    final reportLabel = vi ? 'Báo hỏng thiết bị' : 'Report device issue';
    final status = online ? l10n.deviceOnline : l10n.deviceOffline;

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Row(
              children: [
                IconButton(
                  onPressed: onClose,
                  icon: const Icon(Icons.close_rounded),
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Tooltip(
                    message: vi ? 'Sửa tên thiết bị' : 'Edit device name',
                    child: InkWell(
                      onTap: onEdit,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    device.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Icon(
                                  Icons.edit_outlined,
                                  size: 14,
                                  color: colors.onSurfaceVariant,
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                Icon(
                                  Icons.circle,
                                  size: 7,
                                  color: online
                                      ? const Color(0xFF16A46F)
                                      : colors.error,
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Expanded(
                                  child: Text(
                                    '$status · $roomName',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (constraints.maxWidth >= 420) ...[
                  IconButton(
                    onPressed: onAssistant,
                    icon: const Icon(Icons.auto_awesome_outlined),
                    tooltip: assistantLabel,
                  ),
                  IconButton(
                    onPressed: onReport,
                    icon: const Icon(Icons.build_outlined),
                    tooltip: reportLabel,
                  ),
                  IconButton(
                    onPressed: onToggleFavorite,
                    icon: Icon(favoriteIcon),
                    tooltip: favoriteLabel,
                  ),
                ] else
                  PopupMenuButton<VoidCallback>(
                    icon: const Icon(Icons.more_vert_rounded),
                    onSelected: (action) => action(),
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: onAssistant,
                        child: Text(assistantLabel),
                      ),
                      PopupMenuItem(value: onReport, child: Text(reportLabel)),
                      PopupMenuItem(
                        value: onToggleFavorite,
                        child: Text(favoriteLabel),
                      ),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class DeviceDetailSummary extends StatelessWidget {
  const DeviceDetailSummary({
    required this.device,
    required this.onTogglePower,
    required this.onEditWattage,
    super.key,
  });

  final Device device;
  final VoidCallback? onTogglePower;
  final VoidCallback onEditWattage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final vi = locale.languageCode == 'vi';
    final online = device.status == DeviceStatus.online;
    final showPower =
        !device.isGate &&
        switch (device.type) {
          DeviceType.lock ||
          DeviceType.sensor ||
          DeviceType.camera ||
          DeviceType.computer => false,
          _ => true,
        };
    final powerColor = switch (device.type) {
      DeviceType.light || DeviceType.ledRgb => const Color(0xFFF59E0B),
      DeviceType.thermostat => const Color(0xFF0EA5E9),
      _ => const Color(0xFF6366F1),
    };
    // TV / điều hoà: không biết trạng thái thật → không tô sáng bật / tắt.
    final active = online && device.isOn && !device.hasUnknownPowerState;
    final tint =
        (device.type == DeviceType.ledRgb ? device.rgbColor : null) ??
        DeviceVisuals.accent(device.type, theme.brightness);
    final (primary, secondary) = _readout(context, vi, online);
    final watts = device.energyWatts;
    final powerLabel = device.hasUnknownPowerState
        ? (vi ? 'Bật / tắt thiết bị' : 'Toggle device power')
        : device.isOn
        ? (vi ? 'Tắt thiết bị' : 'Turn device off')
        : (vi ? 'Bật thiết bị' : 'Turn device on');

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors.surfaceContainerLow, colors.surface],
        ),
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          12,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(
                      tint.withValues(alpha: active ? 0.20 : 0.10),
                      colors.surfaceContainerLow,
                    ),
                    border: Border.all(color: tint.withValues(alpha: 0.40)),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: (active ? tint : colors.shadow).withValues(
                          alpha: active ? 0.20 : 0.07,
                        ),
                        offset: const Offset(0, 4),
                        blurRadius: 14,
                      ),
                    ],
                  ),
                  child: DeviceArtwork(
                    deviceType: device.rawType ?? device.type.name,
                    name: device.name,
                    isOn: device.isOn,
                    isOnline: online,
                    gateState: device.gateState,
                    size: 68,
                    fallbackIcon: DeviceVisuals.iconFor(device),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        primary,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (secondary != null)
                        Text(
                          secondary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                if (showPower) ...[
                  const SizedBox(width: AppSpacing.sm),
                  IconButton.filledTonal(
                    onPressed: online ? onTogglePower : null,
                    tooltip: powerLabel,
                    icon: const Icon(Icons.power_settings_new_rounded),
                    style: IconButton.styleFrom(
                      fixedSize: const Size.square(52),
                      backgroundColor: active
                          ? powerColor
                          : colors.surfaceContainerHighest,
                      foregroundColor:
                          active &&
                              ThemeData.estimateBrightnessForColor(
                                    powerColor,
                                  ) ==
                                  Brightness.light
                          ? const Color(0xFF172033)
                          : active
                          ? Colors.white
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
            if (watts != null && watts.isFinite && watts > 0) ...[
              const SizedBox(height: AppSpacing.sm),
              ActionChip(
                avatar: const Icon(Icons.bolt_rounded, size: 16),
                label: Text(
                  '${NumberFormat('0.#', locale.toLanguageTag()).format(watts)} W',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                tooltip: vi ? 'Sửa công suất định mức' : 'Edit rated wattage',
                onPressed: onEditWattage,
              ),
            ],
          ],
        ),
      ),
    );
  }

  (String, String?) _readout(BuildContext context, bool vi, bool online) {
    final l10n = context.l10n;
    if (!online) {
      return (
        l10n.deviceOffline,
        vi ? 'Mất kết nối với thiết bị' : 'Device disconnected',
      );
    }
    if (device.isGate) {
      final state = switch (device.gateState?.trim().toUpperCase()) {
        'OPEN' => vi ? 'Đã mở' : 'Open',
        'OPENING' => vi ? 'Đang mở' : 'Opening',
        'CLOSING' => vi ? 'Đang đóng' : 'Closing',
        'CLOSED' || 'CLOSE' => vi ? 'Đã đóng' : 'Closed',
        'STOPPED' || 'STOP' => vi ? 'Tạm dừng' : 'Stopped',
        _ => l10n.deviceOnline,
      };
      return (state, null);
    }

    // TV / điều hoà không biết trạng thái thật → không hiện bật / tắt.
    final power = device.hasUnknownPowerState
        ? l10n.deviceOnline
        : (device.isOn ? l10n.deviceOn : l10n.deviceOff);
    final temperature = device.temperature;
    final humidity = device.humidity;
    final brightness = device.brightness;
    final fanLevel = int.tryParse(device.acFan ?? '');

    return switch (device.type) {
      DeviceType.light || DeviceType.ledRgb
          when device.isOn && brightness != null =>
        ('$power · $brightness%', null),
      DeviceType.thermostat
          when (device.isOn || device.hasUnknownPowerState) &&
              temperature != null =>
        ('$temperature °C', _acModeLabel(vi)),
      DeviceType.sensor => (
        temperature != null ? '$temperature °C' : l10n.deviceOnline,
        humidity != null ? '${vi ? 'Độ ẩm' : 'Humidity'} $humidity%' : null,
      ),
      DeviceType.fan when device.isOn && fanLevel != null && fanLevel > 0 => (
        '$power · ${vi ? 'Mức' : 'Level'} $fanLevel',
        null,
      ),
      DeviceType.lock => (device.isOn ? l10n.locked : l10n.unlocked, null),
      DeviceType.tv => (
        power,
        vi ? 'Điều khiển hồng ngoại' : 'Infrared control',
      ),
      DeviceType.camera => (vi ? 'Sẵn sàng' : 'Ready', null),
      _ => (power, null),
    };
  }

  String? _acModeLabel(bool vi) => switch (device.acMode?.toUpperCase()) {
    'COOL' => vi ? 'Làm lạnh' : 'Cool',
    'HEAT' => vi ? 'Sưởi' : 'Heat',
    'DRY' => vi ? 'Hút ẩm' : 'Dry',
    'FAN' => vi ? 'Quạt' : 'Fan',
    'AUTO' => vi ? 'Tự động' : 'Auto',
    _ => null,
  };
}
