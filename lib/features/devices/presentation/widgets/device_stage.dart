import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/localization/l10n_extensions.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/glass_tokens.dart';
import '../../../../core/widgets/glass/glass.dart';
import '../../data/device_providers.dart';
import '../../domain/device.dart';
import '../device_visuals.dart';
import 'device_model_view.dart';

/// "Sân khấu" của màn chi tiết thiết bị (cột trái trên tablet, nửa trên
/// trên điện thoại): mô hình 3D xoay được ở giữa, thanh tiêu đề nổi,
/// chip công suất, thước độ sáng dọc (đèn), giá trị lớn nét mảnh và nút
/// nguồn dạng pill — bám theo màn "Smart light" của ảnh mẫu.
class DeviceStage extends ConsumerWidget {
  const DeviceStage({
    required this.device,
    required this.accent,
    required this.onBack,
    required this.onMore,
    this.onEditWattage,
    this.overlay,
    super.key,
  });

  final Device device;
  final Color accent;
  final VoidCallback onBack;
  final VoidCallback onMore;
  final VoidCallback? onEditWattage;

  /// Lớp phủ tuỳ chọn trên mô hình (VD: OSD âm lượng của remote TV).
  final Widget? overlay;

  bool get _hasRuler =>
      device.type == DeviceType.light || device.type == DeviceType.ledRgb;

  bool get _hasPower =>
      device.type != DeviceType.lock &&
      device.type != DeviceType.sensor &&
      !device.isGate;

  Future<void> _toggleFavorite(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final added = await ref
        .read(devicesControllerProvider.notifier)
        .toggleFavorite(device.id);
    if (added == null) return; // Lỗi đã được báo qua snackbar của controller.
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            added
                ? 'Đã thêm "${device.name}" vào Thiết bị yêu thích'
                : 'Đã bỏ "${device.name}" khỏi Thiết bị yêu thích',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final spec = DeviceVisuals.model(device);
    final productImage = DeviceVisuals.productImage(device);
    final glowOn =
        device.isOn ||
        device.type == DeviceType.lock ||
        device.hasUnknownPowerState;
    final offline = device.status == DeviceStatus.offline;
    final isFavorite = device.isFavorite;

    final model = spec != null
        ? DeviceModelView(device: device, spec: spec)
        : _NoModel(device: device, image: productImage, accent: accent);

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 460;
        final pad = compact ? AppSpacing.md : AppSpacing.lg;

        // Sân khấu kính mờ: nền màu phía sau xuyên qua, model 3D nền
        // trong suốt nổi trên tấm kính.
        return GlassContainer(
          radius: AppRadius.hero + 4,
          blur: GlassTokens.blurLg,
          shadows: GlassTokens.shadowSoft,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Quầng sáng theo trạng thái thiết bị.
              IgnorePointer(
                child: AnimatedContainer(
                  duration: GlassTokens.durationSlow,
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, 0.05),
                      radius: 0.75,
                      colors: [
                        accent.withValues(alpha: glowOn ? 0.22 : 0.0),
                        accent.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              // Mô hình 3D.
              Positioned.fill(
                top: compact ? 64 : 84,
                bottom: compact ? 64 : 92,
                left: _hasRuler ? (compact ? 56 : 76) : pad,
                right: pad,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  child: model,
                ),
              ),
              if (overlay != null)
                Positioned.fill(child: IgnorePointer(child: overlay)),
              // Thanh tiêu đề nổi.
              Positioned(
                top: pad,
                left: pad,
                right: pad,
                child: Row(
                  children: [
                    GlassIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).backButtonTooltip,
                      onTap: onBack,
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            device.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium,
                          ),
                          if (device.subtitle?.isNotEmpty ?? false)
                            Text(
                              device.subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.5,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    GlassIconButton(
                      icon: Icons.auto_awesome_rounded,
                      tooltip: 'Hỏi trợ lý bảo trì',
                      onTap: () => context.push(
                        '/maintenance/assistant?deviceId='
                        '${Uri.encodeQueryComponent(device.id)}',
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    GlassIconButton(
                      icon: Icons.build_rounded,
                      tooltip: 'Tạo yêu cầu bảo trì',
                      onTap: () => context.push(
                        '/maintenance/new?deviceId='
                        '${Uri.encodeQueryComponent(device.id)}',
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    GlassIconButton(
                      icon: isFavorite
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      iconColor: isFavorite ? AppColors.warning : null,
                      tooltip: isFavorite ? 'Bỏ yêu thích' : 'Yêu thích',
                      onTap: () => _toggleFavorite(context, ref),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    GlassIconButton(
                      icon: Icons.more_vert_rounded,
                      tooltip: 'Tuỳ chọn',
                      onTap: onMore,
                    ),
                  ],
                ),
              ),
              // Chip công suất (chạm để đổi).
              Positioned(
                top: pad + (compact ? 52 : 60),
                right: pad,
                child: _EnergyChip(
                  watts: device.energyWatts,
                  onTap: onEditWattage,
                ),
              ),
              if (DeviceModelView.isSupported && spec != null && !compact)
                Positioned(
                  top: pad + 64,
                  left: _hasRuler ? 76 : pad,
                  child: const _RotateHint(),
                ),
              // Thước độ sáng dọc cho đèn.
              if (_hasRuler)
                Positioned(
                  left: pad,
                  top: compact ? 72 : 100,
                  bottom: compact ? 76 : 120,
                  width: 40,
                  child: _BrightnessRuler(
                    value: device.isOn ? (device.brightness ?? 0) / 100 : 0,
                    accent: AppColors.primary,
                    enabled: !offline,
                    onChangeEnd: (value) {
                      ref
                          .read(devicesControllerProvider.notifier)
                          .updateDevice(
                            device.id,
                            DeviceCommand(
                              brightness: (value * 100).round(),
                              isOn: value > 0,
                            ),
                          );
                    },
                  ),
                ),
              // Giá trị lớn + nhãn (TV không có giá trị nào đáng hiện:
              // trạng thái bật / tắt không biết được).
              if (device.type != DeviceType.tv)
                Positioned(
                  left: pad + 4,
                  bottom: pad,
                  right: _hasPower ? 180 : pad,
                  child: _BigValue(device: device, compact: compact),
                ),
              if (_hasPower)
                Positioned(
                  right: pad,
                  bottom: pad,
                  child: PowerPill(
                    isOn: device.isOn,
                    showState: !device.hasUnknownPowerState,
                    enabled:
                        !offline && (device.isOn || device.canPowerOnRemotely),
                    onTap: () => ref
                        .read(devicesControllerProvider.notifier)
                        .updateDevice(
                          device.id,
                          DeviceCommand(isOn: !device.isOn),
                        ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _NoModel extends StatelessWidget {
  const _NoModel({
    required this.device,
    required this.image,
    required this.accent,
  });

  final Device device;
  final String? image;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final icon = Center(
      child: Container(
        width: 150,
        height: 150,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          boxShadow: GlassTokens.glow(
            device.isOn ? accent : Colors.black,
            intensity: device.isOn ? 0.8 : 0.25,
          ),
        ),
        child: Icon(
          DeviceVisuals.iconFor(device),
          size: 64,
          color: device.isOn
              ? AppColors.ink
              : theme.colorScheme.onSurface.withValues(alpha: 0.3),
        ),
      ),
    );
    if (image == null) return icon;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Image.asset(
        image!,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => icon,
      ),
    );
  }
}

class _RotateHint extends StatelessWidget {
  const _RotateHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.threesixty_rounded,
          size: 16,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
        ),
        const SizedBox(width: 4),
        Text(
          'Kéo để xoay',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
          ),
        ),
      ],
    );
  }
}

class _EnergyChip extends StatelessWidget {
  const _EnergyChip({required this.watts, this.onTap});

  final double? watts;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = watts == null || watts! <= 0
        ? '--'
        : watts!.toStringAsFixed(watts! >= 100 ? 0 : 1);
    return Semantics(
      button: onTap != null,
      label: 'Công suất',
      child: GestureDetector(
        onTap: onTap,
        child: GlassContainer(
          radius: AppRadius.pill,
          blur: GlassTokens.blurSm,
          fill: Colors.white.withValues(alpha: 0.92),
          shadows: GlassTokens.shadowSoft,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              const Icon(
                Icons.bolt_rounded,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 2),
              Text(value, style: theme.textTheme.titleMedium),
              const SizedBox(width: 2),
              Text(
                'W',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BigValue extends StatelessWidget {
  const _BigValue({required this.device, required this.compact});

  final Device device;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    final (String value, String label) = switch (device.type) {
      DeviceType.light || DeviceType.ledRgb => (
        device.isOn ? '${device.brightness ?? 100}%' : '0%',
        'Độ sáng',
      ),
      DeviceType.thermostat => (
        device.temperature != null ? '${device.temperature}°' : '--°',
        'Nhiệt độ đặt',
      ),
      DeviceType.sensor => (
        device.temperature != null
            ? '${device.temperature}°'
            : (device.humidity != null ? '${device.humidity}%' : '--'),
        device.humidity != null && device.temperature != null
            ? 'Độ ẩm ${device.humidity}%'
            : l10n.deviceOnline,
      ),
      DeviceType.lock when device.isGate => (
        switch (device.gateState) {
          'OPENING' => 'Đang mở',
          'CLOSING' => 'Đang đóng',
          'STOPPED' => 'Tạm dừng',
          _ =>
            (device.gateState == 'CLOSED' ||
                    (device.gateState == null && device.isOn))
                ? 'Đã đóng'
                : 'Đang mở',
        },
        '${device.gateNoun[0].toUpperCase()}${device.gateNoun.substring(1)}',
      ),
      DeviceType.lock => (
        device.isOn ? l10n.locked : l10n.unlocked,
        l10n.battery,
      ),
      DeviceType.computer => (
        device.isOn ? 'On' : 'Off',
        device.isOn ? 'Đang được sử dụng' : 'Máy tính đang tắt',
      ),
      _ => (
        device.isOn ? 'On' : 'Off',
        device.status == DeviceStatus.offline
            ? l10n.deviceOffline
            : l10n.deviceOnline,
      ),
    };

    final style =
        (compact ? theme.textTheme.displaySmall : theme.textTheme.displayMedium)
            ?.copyWith(color: AppColors.ink);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AnimatedSwitcher(
            duration: GlassTokens.durationMed,
            child: Text(value, key: ValueKey(value), style: style),
          ),
        ),
        Text(
          label,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
      ],
    );
  }
}

/// Pill công tắc kiểu "Switch On" của ảnh mẫu: nút tròn cam + nhãn.
class PowerPill extends StatelessWidget {
  const PowerPill({
    required this.isOn,
    required this.onTap,
    this.enabled = true,
    this.showState = true,
    super.key,
  });

  final bool isOn;
  final bool enabled;
  final VoidCallback onTap;

  /// false (TV / điều hoà): không biết trạng thái thật → chỉ còn nút công tắc
  /// trung tính, không hiện chữ On / Off.
  final bool showState;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isOn = this.isOn && showState;
    return Semantics(
      button: true,
      toggled: showState ? isOn : null,
      enabled: enabled,
      label: 'Nguồn',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled
            ? () {
                HapticFeedback.mediumImpact();
                onTap();
              }
            : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.45,
          child: GlassContainer(
            radius: AppRadius.pill,
            blur: GlassTokens.blurMd,
            fill: Colors.white.withValues(alpha: 0.92),
            shadows: GlassTokens.shadowSoft,
            padding: showState
                ? const EdgeInsets.fromLTRB(6, 6, 20, 6)
                : const EdgeInsets.all(6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: GlassTokens.durationMed,
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isOn ? AppColors.primary : Colors.white,
                    border: isOn
                        ? null
                        : Border.all(color: AppColors.primary, width: 2),
                    boxShadow: isOn
                        ? GlassTokens.glow(AppColors.primary, intensity: 1)
                        : null,
                  ),
                  child: Icon(
                    Icons.power_settings_new_rounded,
                    color: isOn ? Colors.white : AppColors.primary,
                    size: 24,
                  ),
                ),
                if (showState) ...[
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Công tắc',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.45,
                          ),
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: GlassTokens.durationFast,
                        child: Text(
                          isOn ? 'On' : 'Off',
                          key: ValueKey(isOn),
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Thước dọc dạng vạch chia (như ảnh mẫu): vạch xám mảnh, cột cam fill
/// từ đáy lên, kim chỉ ngang + tam giác. Chỉ gửi lệnh khi thả tay để
/// không spam thiết bị trong lúc kéo.
class _BrightnessRuler extends StatefulWidget {
  const _BrightnessRuler({
    required this.value,
    required this.accent,
    required this.onChangeEnd,
    this.enabled = true,
  });

  final double value;
  final Color accent;
  final bool enabled;
  final ValueChanged<double> onChangeEnd;

  @override
  State<_BrightnessRuler> createState() => _BrightnessRulerState();
}

class _BrightnessRulerState extends State<_BrightnessRuler> {
  double? _drag;

  double get _value => (_drag ?? widget.value).clamp(0.0, 1.0);

  void _update(double dy, double height) {
    final next = (1 - dy / height).clamp(0.0, 1.0);
    if (((next * 100).round()) != ((_value * 100).round())) {
      HapticFeedback.selectionClick();
    }
    setState(() => _drag = next);
  }

  void _end() {
    final v = _value;
    setState(() => _drag = null);
    widget.onChangeEnd(v);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      slider: true,
      label: 'Độ sáng',
      value: '${(_value * 100).round()}%',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final h = constraints.maxHeight;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: widget.enabled
                ? (d) => _update(d.localPosition.dy, h)
                : null,
            onVerticalDragUpdate: widget.enabled
                ? (d) => _update(d.localPosition.dy, h)
                : null,
            onVerticalDragEnd: widget.enabled ? (_) => _end() : null,
            onTapUp: widget.enabled
                ? (d) {
                    _update(d.localPosition.dy, h);
                    _end();
                  }
                : null,
            child: CustomPaint(
              painter: _RulerPainter(
                value: _value,
                accent: widget.accent,
                tick: AppColors.ink.withValues(alpha: 0.22),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RulerPainter extends CustomPainter {
  _RulerPainter({
    required this.value,
    required this.accent,
    required this.tick,
  });

  final double value;
  final Color accent;
  final Color tick;

  @override
  void paint(Canvas canvas, Size size) {
    final tickPaint = Paint()
      ..color = tick
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    const step = 5.0;
    final count = (size.height / step).floor();
    for (var i = 0; i <= count; i++) {
      final y = size.height - i * step;
      final long = i % 5 == 0;
      canvas.drawLine(
        Offset(long ? 0 : 6, y),
        Offset(size.width * (long ? 0.62 : 0.48), y),
        tickPaint,
      );
    }

    // Cột cam fill từ đáy lên.
    final barX = size.width * 0.78;
    final barWidth = 8.0;
    final top = size.height * (1 - value);
    final track = RRect.fromRectAndRadius(
      Rect.fromLTWH(barX - barWidth / 2, 0, barWidth, size.height),
      const Radius.circular(8),
    );
    canvas.drawRRect(track, Paint()..color = tick.withValues(alpha: 0.12));
    final fill = RRect.fromRectAndRadius(
      Rect.fromLTWH(barX - barWidth / 2, top, barWidth, size.height - top),
      const Radius.circular(8),
    );
    canvas.drawRRect(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [accent, accent.withValues(alpha: 0.75)],
        ).createShader(fill.outerRect),
    );

    // Kim chỉ + tam giác.
    final needle = Paint()
      ..color = accent
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, top), Offset(barX, top), needle);
    final path = Path()
      ..moveTo(barX + barWidth / 2 + 2, top)
      ..lineTo(barX + barWidth / 2 + 10, top - 6)
      ..lineTo(barX + barWidth / 2 + 10, top + 6)
      ..close();
    canvas.drawPath(path, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(_RulerPainter old) =>
      old.value != value || old.accent != accent || old.tick != tick;
}
