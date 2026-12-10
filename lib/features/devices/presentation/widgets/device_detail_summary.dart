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
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          children: [
            IconButton(
              onPressed: onClose,
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Tooltip(
                message: vi ? 'Sửa tên thiết bị' : 'Edit device name',
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onEdit,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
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
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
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
                                    ? const Color(0xFF0D7A56)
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
            ),
            IconButton(
              onPressed: onToggleFavorite,
              icon: Icon(
                favoriteIcon,
                color: device.isFavorite
                    ? const Color(0xFFD97706)
                    : colors.onSurfaceVariant,
              ),
              tooltip: favoriteLabel,
            ),
            PopupMenuButton<VoidCallback>(
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (action) => action(),
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: onAssistant,
                  child: Row(
                    children: [
                      const Icon(Icons.auto_awesome_outlined, size: 18),
                      const SizedBox(width: 10),
                      Text(assistantLabel),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: onReport,
                  child: Row(
                    children: [
                      const Icon(Icons.build_outlined, size: 18),
                      const SizedBox(width: 10),
                      Text(reportLabel),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: onEdit,
                  child: Row(
                    children: [
                      const Icon(Icons.edit_outlined, size: 18),
                      const SizedBox(width: 10),
                      Text(vi ? 'Sửa tên & phòng' : 'Edit name & room'),
                    ],
                  ),
                ),
              ],
            ),
          ],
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
    this.showEnergyDetails = false,
    this.energyKwh,
    this.energyCostVnd,
    this.ratedWattage,
    this.lastSeen,
    this.shadowDeltaCount = 0,
    this.isReconcilingShadow = false,
    this.onRetryConnection,
    this.onReconcileShadow,
    super.key,
  });

  final Device device;
  final VoidCallback? onTogglePower;
  final VoidCallback onEditWattage;
  final bool showEnergyDetails;
  final double? energyKwh;
  final num? energyCostVnd;
  final num? ratedWattage;
  final DateTime? lastSeen;
  final int shadowDeltaCount;
  final bool isReconcilingShadow;
  final VoidCallback? onRetryConnection;
  final VoidCallback? onReconcileShadow;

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
      DeviceType.thermostat => colors.primary,
      _ => colors.primary,
    };
    final active = online && device.isOn;
    final tint =
        (device.type == DeviceType.ledRgb ? device.rgbColor : null) ??
        DeviceVisuals.accent(device.type, theme.brightness);
    final (primary, secondary) = _readout(context, vi, online);
    final watts = device.energyWatts ?? ratedWattage;
    final energy = energyKwh;
    final cost = energyCostVnd;
    final decimals = NumberFormat('0.#', locale.toLanguageTag());
    final showWattage = watts != null && watts.isFinite && watts > 0;
    final powerLabel = device.isOn
        ? (vi ? 'Tắt thiết bị' : 'Turn device off')
        : (vi ? 'Bật thiết bị' : 'Turn device on');

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          12,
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
                      tint.withValues(alpha: active ? 0.18 : 0.08),
                      colors.surface,
                    ),
                    border: Border.all(color: tint.withValues(alpha: 0.35)),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: DeviceArtwork(
                    deviceType: device.rawType ?? device.type.name,
                    name: device.name,
                    isOn: device.isOn,
                    isOnline: online,
                    gateState: device.gateState,
                    size: 54,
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
            if (showWattage || energy != null || lastSeen != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (showWattage)
                    Tooltip(
                      message: vi
                          ? 'Sửa công suất định mức'
                          : 'Edit rated wattage',
                      child: Material(
                        color: colors.surface,
                        shape: StadiumBorder(
                          side: BorderSide(color: colors.outlineVariant),
                        ),
                        child: InkWell(
                          customBorder: const StadiumBorder(),
                          onTap: onEditWattage,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.bolt_rounded,
                                  size: 14,
                                  color: colors.primary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  showEnergyDetails && showPower
                                      ? '~${decimals.format(watts)} W'
                                      : '${decimals.format(watts)} W',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (energy != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: ShapeDecoration(
                        color: colors.surface,
                        shape: StadiumBorder(
                          side: BorderSide(color: colors.outlineVariant),
                        ),
                      ),
                      child: Text(
                        '${decimals.format(energy)} kWh${cost == null ? '' : ' · ${NumberFormat.decimalPattern(locale.toLanguageTag()).format(cost)} ₫'}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  if (lastSeen != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: ShapeDecoration(
                        color: colors.surface,
                        shape: StadiumBorder(
                          side: BorderSide(color: colors.outlineVariant),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 13,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _formatLastSeen(lastSeen!, vi),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            if (!online) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm + 2),
                decoration: BoxDecoration(
                  color: colors.errorContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colors.error.withValues(alpha: 0.30),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.wifi_off_rounded,
                      size: 18,
                      color: colors.error,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            vi
                                ? 'Thiết bị hiện không phản hồi'
                                : 'Device is not responding',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.onErrorContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            vi
                                ? 'Kiểm tra nguồn điện hoặc Wi-Fi'
                                : 'Check power or Wi-Fi connection',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11,
                              color: colors.onErrorContainer.withValues(
                                alpha: 0.85,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (onRetryConnection != null)
                      TextButton(
                        onPressed: onRetryConnection,
                        child: Text(vi ? 'Thử kết nối lại' : 'Retry'),
                      ),
                  ],
                ),
              ),
            ] else if (shadowDeltaCount > 0) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm + 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.sync_problem_rounded,
                      size: 18,
                      color: Color(0xFFD97706),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            vi ? 'Chưa đồng bộ lệnh' : 'State out of sync',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: const Color(0xFF92400E),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            vi
                                ? 'Lệch $shadowDeltaCount trạng thái với thiết bị thực tế'
                                : '$shadowDeltaCount states pending sync',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11,
                              color: const Color(0xFF92400E),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (onReconcileShadow != null)
                      FilledButton.tonal(
                        onPressed:
                            isReconcilingShadow ? null : onReconcileShadow,
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          minimumSize: const Size(0, 32),
                        ),
                        child: Text(
                          isReconcilingShadow
                              ? (vi ? 'Đang đồng bộ...' : 'Syncing...')
                              : (vi ? 'Đồng bộ ngay' : 'Sync now'),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatLastSeen(DateTime time, bool vi) {
    final diff = DateTime.now().difference(time.toLocal());
    if (diff.inSeconds < 60) return vi ? 'Vừa cập nhật' : 'Just now';
    if (diff.inMinutes < 60) {
      return vi ? '${diff.inMinutes} phút trước' : '${diff.inMinutes}m ago';
    }
    if (diff.inHours < 24) {
      return vi ? '${diff.inHours} giờ trước' : '${diff.inHours}h ago';
    }
    return vi ? '${diff.inDays} ngày trước' : '${diff.inDays}d ago';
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

    final power = device.isOn ? l10n.deviceOn : l10n.deviceOff;
    final temperature = device.temperature;
    final humidity = device.humidity;
    final brightness = device.brightness;
    final fanLevel = int.tryParse(device.acFan ?? '');

    return switch (device.type) {
      DeviceType.light || DeviceType.ledRgb
          when device.isOn && brightness != null =>
        ('$power · $brightness%', null),
      DeviceType.thermostat when device.isOn && temperature != null => (
        '$temperature °C',
        _acModeLabel(vi),
      ),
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
