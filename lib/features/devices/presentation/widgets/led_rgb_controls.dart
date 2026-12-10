import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/glass_tokens.dart';
import '../../../../core/network/network_client.dart';
import '../../data/device_providers.dart';
import '../../domain/device.dart';
import 'color_spectrum_slider.dart';
import 'device_detail_info.dart';

part 'led_saved_colors.dart';

/// Bảng điều khiển LED RGB với:
/// 1. Tắt/bật với hiệu ứng ánh sáng đồng bộ.
/// 2. Dải màu RGB vuốt chọn mượt mà (không cần nhập tay chỉ số).
/// 3. Thanh trượt độ sáng kéo lên / kéo xuống trực quan.
/// 4. Các phím màu nhanh (presets) thẩm mỹ cao.
/// 5. Gọi API tương ứng từ iot-led.http (`POWER_ON`, `POWER_OFF`, `SET_RGB`, `SET_BRIGHTNESS`).
class LedRgbControls extends ConsumerStatefulWidget {
  const LedRgbControls({required this.device, required this.accent, super.key});

  final Device device;
  final Color accent;

  @override
  ConsumerState<LedRgbControls> createState() => _LedRgbControlsState();
}

class _LedRgbControlsState extends ConsumerState<LedRgbControls> {
  late Color _currentColor;
  late double _brightness; // 0.0 -> 1.0
  bool _customColorTab = false;

  static const List<(String, Color)> _presets = [
    ('Ấm', Color(0xFFFFE4C4)),
    ('Trắng', Color(0xFFF0F8FF)),
    ('Cyan', Color(0xFF00E5FF)),
    ('Xanh dương', Color(0xFF3B82F6)),
    ('Tím', Color(0xFFA855F7)),
    ('Cam', Color(0xFFFF7A00)),
    ('Đỏ neon', Color(0xFFFF2D55)),
    ('Xanh lục', Color(0xFF34D399)),
  ];

  @override
  void initState() {
    super.initState();
    _currentColor = widget.device.rgbColor ?? widget.accent;
    _brightness = ((widget.device.brightness ?? 80) / 100.0).clamp(0.0, 1.0);
  }

  @override
  void didUpdateWidget(LedRgbControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Chỉ đồng bộ khi giá trị của thiết bị thực sự đổi — tránh mỗi lần màn
    // rebuild (realtime, health...) lại ghi đè màu/độ sáng người dùng đang chọn.
    final newColor = widget.device.rgbColor;
    if (newColor != null && newColor != oldWidget.device.rgbColor) {
      _currentColor = newColor;
    }
    final newBrightness = widget.device.brightness;
    if (newBrightness != null && newBrightness != oldWidget.device.brightness) {
      _brightness = (newBrightness / 100.0).clamp(0.0, 1.0);
    }
  }

  void _sendRgb(Color color) {
    setState(() => _currentColor = color);
    final r = (color.r * 255.0).round() & 0xff;
    final g = (color.g * 255.0).round() & 0xff;
    final b = (color.b * 255.0).round() & 0xff;
    ref
        .read(devicesControllerProvider.notifier)
        .updateDevice(
          widget.device.id,
          DeviceCommand(r: r, g: g, b: b, isOn: true),
        );
  }

  void _sendBrightness(double value) {
    final intLevel = (value * 100).round();
    setState(() => _brightness = value);
    ref
        .read(devicesControllerProvider.notifier)
        .updateDevice(
          widget.device.id,
          DeviceCommand(brightness: intLevel, isOn: intLevel > 0),
        );
  }

  void _togglePower() {
    HapticFeedback.mediumImpact();
    ref
        .read(devicesControllerProvider.notifier)
        .updateDevice(
          widget.device.id,
          DeviceCommand(isOn: !widget.device.isOn),
        );
  }

  @override
  Widget build(BuildContext context) {
    final device = widget.device;
    final isOn = device.isOn;
    final effectiveColor = isOn ? _currentColor : AppColors.onDarkMuted;
    final rVal = (effectiveColor.r * 255.0).round() & 0xff;
    final gVal = (effectiveColor.g * 255.0).round() & 0xff;
    final bVal = (effectiveColor.b * 255.0).round() & 0xff;

    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Tâm điều khiển tròn phát sáng (chạm để bật/tắt, khớp Web) ──
            Center(
              child: GestureDetector(
                onTap: _togglePower,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedContainer(
                      duration: GlassTokens.durationSlow,
                      width: 112,
                      height: 112,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: isOn
                              ? [
                                  effectiveColor.withValues(alpha: 0.42),
                                  effectiveColor.withValues(alpha: 0.14),
                                ]
                              : [
                                  AppColors.ink.withValues(alpha: 0.06),
                                  AppColors.ink.withValues(alpha: 0.03),
                                ],
                        ),
                        border: Border.all(
                          color: isOn
                              ? effectiveColor
                              : AppColors.ink.withValues(alpha: 0.18),
                          width: 2.5,
                        ),
                        boxShadow: isOn
                            ? GlassTokens.glow(effectiveColor, intensity: 0.85)
                            : GlassTokens.shadowSoft,
                      ),
                      child: Icon(
                        isOn
                            ? Icons.lightbulb_rounded
                            : Icons.lightbulb_outline_rounded,
                        color: isOn ? effectiveColor : AppColors.ink54,
                        size: 46,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      isOn
                          ? 'Đang bật · ${(_brightness * 100).round()}%'
                          : 'Đang tắt',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Chạm vào đèn để bật/tắt',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.ink54,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: AppSpacing.lg),

            // ── Thanh trượt độ sáng ngang toàn chiều rộng (khớp Web) ──
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.ink.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(
                  color: AppColors.ink.withValues(alpha: 0.10),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.wb_sunny_outlined,
                            size: 18,
                            color: isOn ? effectiveColor : AppColors.ink54,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Độ sáng',
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink,
                                ),
                          ),
                        ],
                      ),
                      Text(
                        '${(_brightness * 100).round()}%',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: isOn ? effectiveColor : AppColors.ink54,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 20,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 11,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 20,
                      ),
                      activeTrackColor: effectiveColor,
                      inactiveTrackColor: AppColors.ink.withValues(alpha: 0.10),
                      thumbColor: Colors.white,
                    ),
                    child: Slider(
                      value: _brightness,
                      onChanged: (val) => setState(() => _brightness = val),
                      onChangeEnd: _sendBrightness,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.lg),

            // ── Phần chọn màu: 2 tab Gợi ý | Tùy chỉnh (khớp Web) ──
            Row(
              children: [
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: effectiveColor,
                    border: Border.all(
                      color: AppColors.ink.withValues(alpha: 0.2),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Màu sắc',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        isOn ? 'RGB($rVal, $gVal, $bVal)' : 'Đèn đang tắt',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: AppColors.ink54,
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  flex: 2,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: SegmentedButton<bool>(
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      segments: const [
                        ButtonSegment(value: false, label: Text('Gợi ý')),
                        ButtonSegment(value: true, label: Text('Tùy chỉnh')),
                      ],
                      selected: {_customColorTab},
                      onSelectionChanged: (sel) =>
                          setState(() => _customColorTab = sel.single),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.md),

            if (!_customColorTab)
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                alignment: WrapAlignment.center,
                children: [
                  for (final (name, color) in _presets)
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        _sendRgb(color);
                      },
                      child: SizedBox(
                        width: 64,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedContainer(
                              duration: GlassTokens.durationFast,
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: color,
                                border: Border.all(
                                  color:
                                      _currentColor.toARGB32() ==
                                              color.toARGB32() &&
                                          isOn
                                      ? AppColors.ink
                                      : AppColors.ink.withValues(alpha: 0.15),
                                  width:
                                      _currentColor.toARGB32() ==
                                              color.toARGB32() &&
                                          isOn
                                      ? 2.5
                                      : 1,
                                ),
                                boxShadow:
                                    _currentColor.toARGB32() ==
                                            color.toARGB32() &&
                                        isOn
                                    ? GlassTokens.glow(color, intensity: 0.7)
                                    : null,
                              ),
                              child:
                                  _currentColor.toARGB32() ==
                                          color.toARGB32() &&
                                      isOn
                                  ? Icon(
                                      Icons.check_rounded,
                                      size: 18,
                                      color:
                                          ThemeData.estimateBrightnessForColor(
                                                color,
                                              ) ==
                                              Brightness.light
                                          ? Colors.black87
                                          : Colors.white,
                                    )
                                  : null,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    fontSize: 11,
                                    color: AppColors.ink70,
                                    fontWeight:
                                        _currentColor.toARGB32() ==
                                                color.toARGB32() &&
                                            isOn
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              )
            else ...[
              ColorSpectrumSlider(
                currentColor: _currentColor,
                onColorChanged: (c) => setState(() => _currentColor = c),
                onColorChangeEnd: _sendRgb,
              ),
              const SizedBox(height: AppSpacing.md),
              _SavedLedColors(
                device: device,
                currentColor: _currentColor,
                onApply: _sendRgb,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
