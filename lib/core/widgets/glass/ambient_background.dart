import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/glass_tokens.dart';

/// Nền toàn màn hình đặt sau lớp kính — đây là thứ làm kính "có gì để mà
/// mờ".
///
/// Light: ảnh phòng khách hiện đại làm mờ + lớp sương sáng + mạng lưới
/// kết nối IoT mảnh ([backgroundImage]) — thẻ kính trượt qua thấy rõ độ mờ.
/// Dark: gradient tối + các orb radial gradient.
///
/// Tất cả đều tĩnh để không phá `pumpAndSettle` trong test.
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({required this.child, super.key});

  final Widget child;

  static const backgroundImage =
      'assets/images/backgrounds/background_smarthome.jpg';

  /// Độ mờ ảnh nền. Lớp sương phủ lên trên lấy từ [GlassTokens.haze].
  static const blurSigma = 14.0;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final alphas = isDark
        ? GlassTokens.orbAlphaDark
        : GlassTokens.orbAlphaLight;

    if (!isDark) {
      return Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: AppColors.auroraCanvasTopLight),
          // Ảnh nền làm mờ (vẽ 1 lần nhờ RepaintBoundary) + lớp sương sáng để
          // chữ / thẻ kính phía trên luôn dễ đọc.
          RepaintBoundary(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(
                sigmaX: blurSigma,
                sigmaY: blurSigma,
                tileMode: TileMode.clamp,
              ),
              child: Image.asset(
                backgroundImage,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: GlassTokens.haze(Colors.white, isDark: false),
            ),
          ),
          child,
        ],
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDark
                  ? const [
                      AppColors.auroraCanvasTop,
                      AppColors.auroraCanvasMid,
                      AppColors.auroraCanvasBottom,
                    ]
                  : const [
                      AppColors.auroraCanvasTopLight,
                      AppColors.auroraCanvasBottomLight,
                    ],
            ),
          ),
        ),
        _Orb(
          alignment: const Alignment(-1.2, -0.9),
          diameterFactor: 0.9,
          color: GlassTokens.orbColors[0],
          alpha: alphas[0],
        ),
        _Orb(
          alignment: const Alignment(1.3, -0.2),
          diameterFactor: 0.75,
          color: GlassTokens.orbColors[1],
          alpha: alphas[1],
        ),
        _Orb(
          alignment: const Alignment(-0.6, 1.2),
          diameterFactor: 0.8,
          color: GlassTokens.orbColors[2],
          alpha: alphas[2],
        ),
        child,
      ],
    );
  }
}

class _Orb extends StatelessWidget {
  const _Orb({
    required this.alignment,
    required this.diameterFactor,
    required this.color,
    required this.alpha,
  });

  final Alignment alignment;
  final double diameterFactor;
  final Color color;
  final double alpha;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final diameter = constraints.biggest.shortestSide * diameterFactor;
        return Align(
          alignment: alignment,
          child: IgnorePointer(
            child: Container(
              width: diameter,
              height: diameter,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    color.withValues(alpha: alpha),
                    color.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
