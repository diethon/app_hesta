import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_radius.dart';
import '../../../app/theme/glass_tokens.dart';
import 'glass_container.dart';

/// Slider dạng track dày (kiểu HomeKit): kéo trực tiếp trên track,
/// phần fill là màu accent, không có thumb rời.
///
/// Khi đang kéo, slider hiển thị theo ngón tay ngay lập tức (giá trị cục bộ),
/// không chờ [value] từ server — tránh hiện tượng thả tay mới thấy thanh chạy.
class GlassSlider extends StatefulWidget {
  const GlassSlider({
    required this.value,
    required this.onChanged,
    this.onChangeEnd,
    this.height = 44,
    this.leadingIcon,
    this.trailingIcon,
    this.label,
    this.labelBuilder,
    super.key,
  });

  /// Giá trị 0..1.
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;
  final double height;
  final IconData? leadingIcon;
  final IconData? trailingIcon;

  /// Nhãn hiển thị giữa track (VD "50%").
  final String? label;

  /// Nhãn tính theo giá trị đang hiển thị (ưu tiên hơn [label]) — cập nhật
  /// liên tục trong lúc kéo.
  final String Function(double value)? labelBuilder;

  @override
  State<GlassSlider> createState() => _GlassSliderState();
}

class _GlassSliderState extends State<GlassSlider> {
  /// Giá trị đang kéo; null khi không tương tác.
  double? _dragValue;

  void _update(Offset localPosition, double width) {
    final next = (localPosition.dx / (width <= 0 ? 1 : width)).clamp(0.0, 1.0);
    setState(() => _dragValue = next);
    widget.onChanged(next);
  }

  void _end() {
    HapticFeedback.lightImpact();
    final value = _dragValue ?? widget.value;
    widget.onChangeEnd?.call(value);
    setState(() => _dragValue = null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;
    final shown = (_dragValue ?? widget.value).clamp(0.0, 1.0);
    final label = widget.labelBuilder?.call(shown) ?? widget.label;

    return Semantics(
      slider: true,
      value: '${(shown * 100).round()}%',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (details) =>
                _update(details.localPosition, width),
            onHorizontalDragUpdate: (details) =>
                _update(details.localPosition, width),
            onHorizontalDragEnd: (_) => _end(),
            onHorizontalDragCancel: () => setState(() => _dragValue = null),
            onTapDown: (details) => _update(details.localPosition, width),
            onTapUp: (_) => _end(),
            onTapCancel: () {
              // Tap bị thua drag: drag sẽ tự gọi _end().
            },
            child: GlassContainer(
              radius: AppRadius.lg,
              blur: GlassTokens.blurSm,
              child: SizedBox(
                height: widget.height,
                child: Stack(
                  children: [
                    // Fill accent theo giá trị. Đang kéo thì bám ngón tay
                    // (không animate), thả ra mới animate mượt.
                    AnimatedFractionallySizedBox(
                      duration: _dragValue != null
                          ? Duration.zero
                          : GlassTokens.durationFast,
                      curve: GlassTokens.curve,
                      alignment: Alignment.centerLeft,
                      widthFactor: shown,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: isDark ? 0.85 : 0.9),
                        ),
                      ),
                    ),
                    // Positioned.fill để icon / nhãn căn giữa theo chiều dọc.
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            if (widget.leadingIcon != null)
                              Icon(
                                widget.leadingIcon,
                                size: 18,
                                color: Colors.white,
                              ),
                            const Spacer(),
                            if (label != null)
                              Text(
                                label,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            const Spacer(),
                            if (widget.trailingIcon != null)
                              Icon(
                                widget.trailingIcon,
                                size: 18,
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.6,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
