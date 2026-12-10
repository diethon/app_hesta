import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/localization/l10n_extensions.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/dashboard_theme.dart';
import '../../../../app/theme/glass_tokens.dart';
import '../../../../core/widgets/glass/glass.dart';
import '../../../rooms/data/room_providers.dart';
import '../../data/device_providers.dart';
import '../../domain/device.dart';
import '../device_visuals.dart';
import 'device_artwork.dart';

/// Thẻ thiết bị kiểu bento (theo ảnh mẫu): tên + mã ở trên, nút nguồn tròn
/// góc phải, ảnh thiết bị ở giữa, chip giá trị + nút mũi tên mở
/// chi tiết nổi trên ảnh.
class DeviceTileCard extends ConsumerWidget {
  const DeviceTileCard({
    required this.device,
    required this.onOpen,
    this.height,
    this.dashboard = false,
    super.key,
  });

  final Device device;
  final VoidCallback onOpen;
  final bool dashboard;

  /// Chiều cao cố định (dùng trong lưới thiết bị); null → co theo cha.
  final double? height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (dashboard) {
      return SizedBox(
        height: height,
        child: _DashboardDeviceTile(device: device, onOpen: onOpen),
      );
    }
    final theme = Theme.of(context);
    final offline = device.status == DeviceStatus.offline;

    final card = GlassCard(
      onTap: onOpen,
      active: device.isOn,
      radius: AppRadius.card,
      blur: GlassTokens.blurLg,
      padding: const EdgeInsets.all(10),
      shadows: GlassTokens.shadowSoft,
      semanticLabel: device.name,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 2, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        device.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        offline
                            ? context.l10n.deviceOffline
                            : (device.subtitle?.isNotEmpty ?? false)
                            ? device.subtitle!
                            : _typeCode(device),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: offline
                              ? AppColors.error
                              : theme.colorScheme.onSurface.withValues(
                                  alpha: 0.5,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                _HeaderAction(device: device),
              ],
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.card - 8),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _ArtworkArea(device: device),
                  if (device.isOverrideActive)
                    Positioned(
                      left: 10,
                      top: 10,
                      child: _FrostChip(
                        icon: Icons.lock_clock_rounded,
                        label: device.formattedOverrideTime,
                        color: AppColors.ink,
                      ),
                    ),
                  Positioned(
                    left: 10,
                    right: 10,
                    bottom: 10,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: _ValueChip(device: device),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _RoundIconButton(
                          icon: Icons.north_east_rounded,
                          onTap: onOpen,
                          tooltip: device.name,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    if (height == null) return card;
    return SizedBox(height: height, child: card);
  }

  static String _typeCode(Device d) {
    final raw = d.rawType;
    if (raw != null && raw.isNotEmpty) return raw.replaceAll('_', ' ');
    return d.type.name.toUpperCase();
  }
}

class _DashboardDeviceTile extends ConsumerWidget {
  const _DashboardDeviceTile({required this.device, required this.onOpen});

  final Device device;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final online = device.status == DeviceStatus.online;
    final rooms = ref.watch(roomsProvider);
    final roomName = rooms
        .where((r) => r.id == device.roomId)
        .firstOrNull
        ?.name;
    final dotColor = !online
        ? DashboardPalette.muted.withValues(alpha: 0.45)
        : (device.isOn ? DashboardPalette.accent : DashboardPalette.positive);

    final isActive = online && device.isOn;
    return DashboardSurface(
      color: isActive ? DashboardPalette.activeTint : DashboardPalette.surface,
      borderColor: isActive
          ? DashboardPalette.activeBorder
          : DashboardPalette.border,
      padding: const EdgeInsets.all(12),
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 44,
                height: 44,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: isActive
                            ? DashboardPalette.surface
                            : DashboardPalette.tint,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: DeviceArtwork(
                        deviceType: device.rawType ?? device.type.name,
                        name: device.name,
                        isOn: device.isOn,
                        isOnline: online,
                        gateState: device.gateState,
                        size: 30,
                        fallbackIcon: DeviceVisuals.iconFor(device),
                      ),
                    ),
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: dotColor,
                          border: Border.all(
                            color: isActive
                                ? DashboardPalette.activeTint
                                : DashboardPalette.surface,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              _HeaderAction(device: device, dashboard: true),
            ],
          ),
          const Spacer(),
          Text(
            device.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: DashboardPalette.ink,
            ),
          ),
          const SizedBox(height: 6),
          _DashboardFooter(device: device, online: online, roomName: roomName),
        ],
      ),
    );
  }
}

class _DashboardFooter extends ConsumerWidget {
  const _DashboardFooter({
    required this.device,
    required this.online,
    required this.roomName,
  });

  final Device device;
  final bool online;
  final String? roomName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    if (device.isGate) {
      final raw = device.gateState?.toUpperCase() ?? '';
      final isOpen = raw == 'OPEN' || raw == 'OPENING';
      final isClosed =
          raw == 'CLOSED' ||
          raw == 'CLOSE' ||
          raw == 'CLOSING' ||
          (raw.isEmpty && device.isOn);
      final isStopped = raw == 'STOPPED' || raw == 'STOP';
      void sendGate(String action) {
        if (!online) return;
        HapticFeedback.mediumImpact();
        ref
            .read(devicesControllerProvider.notifier)
            .updateDevice(device.id, DeviceCommand(gateAction: action));
      }

      return Row(
        children: [
          Expanded(
            child: _MiniGatePill(
              label: 'Mở',
              active: isOpen,
              enabled: online,
              onTap: () => sendGate('OPEN'),
            ),
          ),
          if (!device.isDoor) ...[
            const SizedBox(width: 4),
            Expanded(
              child: _MiniGatePill(
                label: 'Dừng',
                active: isStopped,
                enabled: online,
                onTap: () => sendGate('STOP'),
              ),
            ),
          ],
          const SizedBox(width: 4),
          Expanded(
            child: _MiniGatePill(
              label: 'Đóng',
              active: isClosed,
              enabled: online,
              onTap: () => sendGate('CLOSE'),
            ),
          ),
        ],
      );
    }

    if (device.type == DeviceType.thermostat) {
      final temp = device.temperature ?? 24;
      final modeLabel = switch (device.acMode?.toUpperCase()) {
        'DRY' => 'Hút ẩm',
        'HEAT' => 'Sưởi',
        'AUTO' => 'Tự động',
        _ => 'Lạnh',
      };
      void stepTemp(int delta) {
        if (!online) return;
        HapticFeedback.selectionClick();
        ref
            .read(devicesControllerProvider.notifier)
            .updateDevice(
              device.id,
              DeviceCommand(
                isAc: true,
                acAction: delta > 0 ? 'TEMPERATURE_PLUS' : 'TEMPERATURE_MINUS',
                temperature: (temp + delta).clamp(16, 32),
              ),
            );
      }

      return Row(
        children: [
          _MiniStep(icon: Icons.remove_rounded, onTap: () => stepTemp(-1)),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '$temp°C',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: DashboardPalette.ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: DashboardPalette.tint,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      modeLabel,
                      maxLines: 1,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: DashboardPalette.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _MiniStep(icon: Icons.add_rounded, onTap: () => stepTemp(1)),
        ],
      );
    }

    final footerText = (roomName != null && roomName!.trim().isNotEmpty)
        ? roomName!
        : (device.subtitle ?? '');
    return Row(
      children: [
        Expanded(
          child: Text(
            footerText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: DashboardPalette.muted,
              fontSize: 11,
            ),
          ),
        ),
        if ((device.type == DeviceType.light ||
                device.type == DeviceType.ledRgb) &&
            device.isOn &&
            device.brightness != null)
          Text(
            '${device.brightness}%',
            style: theme.textTheme.labelSmall?.copyWith(
              color: DashboardPalette.accent,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );
  }
}

class _MiniGatePill extends StatelessWidget {
  const _MiniGatePill({
    required this.label,
    required this.active,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool active;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 5),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? DashboardPalette.accentSoft : DashboardPalette.tint,
          borderRadius: BorderRadius.circular(8),
          border: active
              ? Border.all(
                  color: DashboardPalette.accent.withValues(alpha: 0.45),
                )
              : null,
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w600,
            color: active
                ? DashboardPalette.accent
                : (enabled ? DashboardPalette.ink : DashboardPalette.muted),
          ),
        ),
      ),
    );
  }
}

/// Góc phải header: nút nguồn tròn (hoặc biểu tượng khoá / cổng).
class _HeaderAction extends ConsumerWidget {
  const _HeaderAction({required this.device, this.dashboard = false});

  final Device device;
  final bool dashboard;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final offline = device.status == DeviceStatus.offline;

    if (device.type == DeviceType.lock) {
      final secured = device.isGate
          ? (device.gateState == 'CLOSED' ||
                (device.gateState == null && device.isOn))
          : device.isOn;
      return Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: secured
              ? AppColors.auroraMintOnLight.withValues(alpha: 0.12)
              : AppColors.auroraWarning.withValues(alpha: 0.16),
        ),
        child: Icon(
          device.isRollingDoor
              ? (secured ? Icons.garage_rounded : Icons.garage_outlined)
              : device.isGate
              ? (secured
                    ? Icons.door_front_door_rounded
                    : Icons.meeting_room_rounded)
              : (secured ? Icons.lock_rounded : Icons.lock_open_rounded),
          size: 19,
          color: secured ? AppColors.auroraMintOnLight : AppColors.warning,
        ),
      );
    }

    if (device.type == DeviceType.sensor) {
      return Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.05),
        ),
        child: Icon(
          DeviceVisuals.iconFor(device),
          size: 19,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
        ),
      );
    }

    final enabled = !offline && (device.isOn || device.canPowerOnRemotely);
    void togglePower() => ref
        .read(devicesControllerProvider.notifier)
        .updateDevice(device.id, DeviceCommand(isOn: !device.isOn));
    if (dashboard) {
      return IconButton.filledTonal(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        padding: EdgeInsets.zero,
        tooltip: device.isOn ? 'Tắt ${device.name}' : 'Bật ${device.name}',
        isSelected: device.isOn,
        onPressed: enabled
            ? () {
                HapticFeedback.mediumImpact();
                togglePower();
              }
            : null,
        style: IconButton.styleFrom(
          fixedSize: const Size(42, 42),
          backgroundColor: device.isOn
              ? DashboardPalette.accent
              : DashboardPalette.tint,
          foregroundColor: device.isOn ? Colors.white : DashboardPalette.muted,
        ),
        icon: const Icon(Icons.power_settings_new_rounded, size: 20),
      );
    }
    return PowerCircleButton(
      isOn: device.isOn,
      enabled: enabled,
      size: 40,
      onTap: togglePower,
    );
  }
}

/// Nút nguồn tròn: ON → đen đặc + bóng, OFF → kính mờ.
class PowerCircleButton extends StatelessWidget {
  const PowerCircleButton({
    required this.isOn,
    required this.onTap,
    this.enabled = true,
    this.size = 44,
    super.key,
  });

  final bool isOn;
  final bool enabled;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      toggled: isOn,
      enabled: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled
            ? () {
                HapticFeedback.mediumImpact();
                onTap();
              }
            : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: AnimatedContainer(
            duration: GlassTokens.durationMed,
            curve: GlassTokens.curve,
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isOn
                  ? AppColors.primary
                  : theme.colorScheme.onSurface.withValues(alpha: 0.05),
              border: isOn
                  ? null
                  : Border.all(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.08,
                      ),
                    ),
              boxShadow: isOn
                  ? GlassTokens.glow(AppColors.primary, intensity: 0.9)
                  : null,
            ),
            child: Icon(
              Icons.power_settings_new_rounded,
              size: size * 0.46,
              color: isOn
                  ? Colors.white
                  : theme.colorScheme.onSurface.withValues(alpha: 0.55),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ảnh thiết bị trên lớp kính, kèm quầng sáng nhẹ khi đang bật.
class _ArtworkArea extends StatelessWidget {
  const _ArtworkArea({required this.device});

  final Device device;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = DeviceVisuals.accent(device.type, theme.brightness);
    final glowing =
        device.isOn &&
        (device.type == DeviceType.light ||
            device.type == DeviceType.ledRgb ||
            device.type == DeviceType.tv ||
            device.type == DeviceType.computer);
    final glowColor = device.type == DeviceType.ledRgb
        ? (device.rgbColor ?? accent)
        : accent;

    return Stack(
      fit: StackFit.expand,
      children: [
        // Quầng sáng sau ảnh khi thiết bị phát sáng đang bật.
        IgnorePointer(
          child: AnimatedOpacity(
            duration: GlassTokens.durationSlow,
            opacity: glowing ? 1 : 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.05),
                  radius: 0.62,
                  colors: [
                    glowColor.withValues(alpha: 0.38),
                    glowColor.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          // Chừa chỗ cho hàng chip + nút ở đáy.
          padding: const EdgeInsets.only(bottom: 44),
          child: Center(
            child: DeviceArtwork(
              deviceType: device.rawType ?? device.type.name,
              name: device.name,
              isOn: device.isOn,
              isOnline: device.status == DeviceStatus.online,
              gateState: device.gateState,
              size: 112,
              fallbackIcon: DeviceVisuals.iconFor(device),
            ),
          ),
        ),
      ],
    );
  }
}

/// Chip giá trị ở góc trái dưới ảnh, đổi theo loại thiết bị.
class _ValueChip extends ConsumerWidget {
  const _ValueChip({required this.device});

  final Device device;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;

    if (device.type == DeviceType.thermostat && device.temperature != null) {
      final controller = ref.read(devicesControllerProvider.notifier);
      void setTemp(int delta) => controller.updateDevice(
        device.id,
        DeviceCommand(
          temperature: ((device.temperature ?? 24) + delta).clamp(16, 30),
        ),
      );
      return _FrostContainer(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _MiniStep(icon: Icons.remove_rounded, onTap: () => setTemp(-1)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                '${device.temperature}°',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            _MiniStep(icon: Icons.add_rounded, onTap: () => setTemp(1)),
          ],
        ),
      );
    }

    if (device.type == DeviceType.lock) {
      if (device.isGate) {
        final state = device.gateState;
        final closed = state == 'CLOSED' || (state == null && device.isOn);
        final label = switch (state) {
          'OPENING' => 'Đang mở',
          'CLOSING' => 'Đang đóng',
          'STOPPED' => 'Tạm dừng',
          _ => closed ? 'Đã đóng' : 'Đang mở',
        };
        return _FrostChip(
          icon: device.isRollingDoor
              ? (closed ? Icons.garage_rounded : Icons.garage_outlined)
              : (closed
                    ? Icons.door_front_door_rounded
                    : Icons.meeting_room_rounded),
          label: label,
          color: closed ? AppColors.auroraMintOnLight : AppColors.warning,
        );
      }
      return _FrostChip(
        icon: device.isOn ? Icons.lock_rounded : Icons.lock_open_rounded,
        label: device.isOn ? l10n.secured : l10n.unlocked,
        color: device.isOn ? AppColors.auroraMintOnLight : AppColors.warning,
      );
    }

    if ((device.type == DeviceType.light || device.type == DeviceType.ledRgb) &&
        device.brightness != null) {
      return _FrostChip(
        icon: Icons.wb_sunny_outlined,
        label: device.isOn ? '${device.brightness}%' : l10n.deviceOff,
        color: device.isOn ? AppColors.primary : null,
      );
    }

    if (device.type == DeviceType.sensor && device.temperature != null) {
      return _FrostChip(
        icon: Icons.thermostat_rounded,
        label: device.humidity != null
            ? '${device.temperature}° · ${device.humidity}%'
            : '${device.temperature}°',
      );
    }

    return _FrostChip(
      icon: device.isOn ? Icons.circle : Icons.circle_outlined,
      iconSize: 9,
      label: device.status == DeviceStatus.offline
          ? l10n.deviceOffline
          : (device.isOn ? l10n.deviceOn : l10n.deviceOff),
      color: device.isOn ? AppColors.primary : null,
    );
  }
}

class _MiniStep extends StatelessWidget {
  const _MiniStep({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.ink.withValues(alpha: 0.06),
        ),
        child: Icon(icon, size: 16, color: AppColors.ink70),
      ),
    );
  }
}

class _FrostChip extends StatelessWidget {
  const _FrostChip({
    required this.icon,
    required this.label,
    this.color,
    this.iconSize = 14,
  });

  final IconData icon;
  final String label;
  final Color? color;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _FrostContainer(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: iconSize, color: color ?? AppColors.ink54),
          const SizedBox(width: 6),
          Text(
            label,
            maxLines: 1,
            style: theme.textTheme.labelMedium?.copyWith(
              color: AppColors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _FrostContainer extends StatelessWidget {
  const _FrostContainer({required this.child, required this.padding});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      radius: AppRadius.pill,
      blur: GlassTokens.blurSm,
      fill: Colors.white.withValues(alpha: 0.55),
      padding: padding,
      child: child,
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: GlassContainer(
          shape: BoxShape.circle,
          blur: GlassTokens.blurSm,
          fill: Colors.white.withValues(alpha: 0.6),
          child: SizedBox.square(
            dimension: 38,
            child: Icon(icon, size: 18, color: AppColors.ink),
          ),
        ),
      ),
    );
  }
}

/// Lưới thẻ thiết bị đều nhau: mọi thẻ cùng chiều cao, xếp theo hàng từ
/// trái sang phải (trước đây là masonry cao/thấp so le khiến danh sách
/// trông lệch — VD điều hoà, cảm biến bị thấp hơn hẳn rèm, quạt).
class DeviceMasonryGrid extends StatelessWidget {
  const DeviceMasonryGrid({
    required this.devices,
    required this.onOpen,
    this.minColumnWidth = 220,
    this.tileHeight = 272,
    this.dashboard = false,
    super.key,
  });

  final List<Device> devices;
  final void Function(Device device) onOpen;
  final double minColumnWidth;
  final double tileHeight;
  final bool dashboard;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = AppSpacing.md;
        final scale = dashboard
            ? MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4)
            : 1.0;
        final cols =
            ((constraints.maxWidth + gap) / (minColumnWidth * scale + gap))
                .floor()
                .clamp(dashboard ? 1 : 2, 5);
        final rows = <Widget>[];
        for (var start = 0; start < devices.length; start += cols) {
          if (rows.isNotEmpty) rows.add(const SizedBox(height: gap));
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < cols; i++) ...[
                  if (i > 0) const SizedBox(width: gap),
                  Expanded(
                    child: start + i < devices.length
                        ? DeviceTileCard(
                            key: ValueKey(devices[start + i].id),
                            device: devices[start + i],
                            height: tileHeight + (scale - 1) * 85,
                            dashboard: dashboard,
                            onOpen: () => onOpen(devices[start + i]),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          );
        }
        return Column(children: rows);
      },
    );
  }
}
