import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../app/theme/app_radius.dart';
import '../../../app/theme/glass_tokens.dart';

/// Ghi đè độ kính cho một nhánh cây widget (mặc định mọi card đã dùng
/// [GlassTokens.fill] + [GlassTokens.blurCardFactor]).
///
/// Chỉ ảnh hưởng [GlassContainer] KHÔNG truyền `fill` riêng; `blur` của
/// từng thẻ được nhân với [blurFactor] thay cho factor mặc định.
class GlassScope extends InheritedWidget {
  const GlassScope({
    required super.child,
    this.fillLight,
    this.fillLightActive,
    this.fillDark,
    this.fillDarkActive,
    this.blurFactor = GlassTokens.blurCardFactor,
    super.key,
  });

  final Color? fillLight;
  final Color? fillLightActive;
  final Color? fillDark;
  final Color? fillDarkActive;
  final double blurFactor;

  static GlassScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassScope>();

  Color? fill(Brightness brightness, {required bool active}) =>
      brightness == Brightness.dark
      ? (active ? fillDarkActive : fillDark)
      : (active ? fillLightActive : fillLight);

  @override
  bool updateShouldNotify(GlassScope oldWidget) =>
      fillLight != oldWidget.fillLight ||
      fillLightActive != oldWidget.fillLightActive ||
      fillDark != oldWidget.fillDark ||
      fillDarkActive != oldWidget.fillDarkActive ||
      blurFactor != oldWidget.blurFactor;
}

/// Thẻ kính nền tảng của design system — điểm DUY NHẤT trong app
/// được phép gọi [BackdropFilter].
///
/// Mọi bề mặt kính (card, app bar, nav, chip, pill…) đều đi qua widget
/// này để đảm bảo blur/fill/viền đồng nhất và mỗi tấm kính được bọc
/// [RepaintBoundary] chống jank.
class GlassContainer extends StatelessWidget {
  const GlassContainer({
    required this.child,
    this.padding,
    this.radius = AppRadius.card,
    this.blur = GlassTokens.blurMd,
    this.active = false,
    this.fill,
    this.borderGradient,
    this.shadows,
    this.shape = BoxShape.rectangle,
    this.clipBehavior = Clip.antiAlias,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;

  /// Bo góc (bỏ qua nếu [shape] là circle).
  final double radius;

  /// Sigma blur — lấy từ [GlassTokens], không truyền số tự chế.
  final double blur;

  /// Active → fill sáng hơn (thẻ đang bật).
  final bool active;

  /// Override fill; mặc định theo [GlassTokens.fill].
  final Color? fill;

  /// Override viền gradient; mặc định [GlassTokens.borderGradient].
  final Gradient? borderGradient;

  /// Bóng/glow vẽ NGOÀI vùng clip (glow accent, shadow mềm).
  final List<BoxShadow>? shadows;

  final BoxShape shape;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final scope = GlassScope.maybeOf(context);
    final effectiveFill =
        fill ??
        scope?.fill(brightness, active: active) ??
        GlassTokens.fill(brightness, active: active);
    // Card dùng fill mặc định → blur nhẹ để nền xuyên qua; thẻ có fill
    // riêng (app bar, nav, sheet, pill…) giữ nguyên blur được truyền.
    final effectiveBlur = fill != null
        ? blur
        : blur * (scope?.blurFactor ?? GlassTokens.blurCardFactor);
    final gradient = borderGradient ?? GlassTokens.borderGradient(brightness);

    final borderRadius = shape == BoxShape.circle
        ? null
        : BorderRadius.circular(radius);

    Widget content = ClipPath(
      clipper: shape == BoxShape.circle
          ? const ShapeBorderClipper(shape: CircleBorder())
          : ShapeBorderClipper(
              shape: RoundedRectangleBorder(borderRadius: borderRadius!),
            ),
      clipBehavior: clipBehavior,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: effectiveBlur, sigmaY: effectiveBlur),
        child: CustomPaint(
          foregroundPainter: _GlassBorderPainter(
            gradient: gradient,
            radius: radius,
            shape: shape,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: effectiveFill,
              shape: shape,
              borderRadius: borderRadius,
            ),
            child: padding == null
                ? child
                : Padding(padding: padding!, child: child),
          ),
        ),
      ),
    );

    if (shadows != null && shadows!.isNotEmpty) {
      content = DecoratedBox(
        decoration: BoxDecoration(
          shape: shape,
          borderRadius: borderRadius,
          boxShadow: shadows,
        ),
        child: content,
      );
    }

    return RepaintBoundary(child: content);
  }
}

class _GlassBorderPainter extends CustomPainter {
  const _GlassBorderPainter({
    required this.gradient,
    required this.radius,
    required this.shape,
  });

  final Gradient gradient;
  final double radius;
  final BoxShape shape;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = gradient.createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = GlassTokens.borderWidth;

    final inset = GlassTokens.borderWidth / 2;
    final inner = rect.deflate(inset);
    if (shape == BoxShape.circle) {
      canvas.drawOval(inner, paint);
    } else {
      // radius có thể là 0 (app bar vuông cạnh) → không được âm sau khi
      // trừ inset, RRect assert radius >= 0.
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          inner,
          Radius.circular(clampDouble(radius - inset, 0, double.infinity)),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_GlassBorderPainter oldDelegate) =>
      oldDelegate.gradient != gradient ||
      oldDelegate.radius != radius ||
      oldDelegate.shape != shape;
}
