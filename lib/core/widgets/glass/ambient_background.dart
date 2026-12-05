import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/glass_tokens.dart';

/// Nền toàn màn hình đặt sau lớp kính — đây là thứ làm kính "có gì để mà
/// mờ".
///
/// Light: nền xanh rất nhạt với hai quầng xanh da trời và bạc hà.
/// Dark: gradient tối + các orb radial gradient.
///
/// Tất cả đều tĩnh để không phá `pumpAndSettle` trong test.
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (!isDark) {
      return Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: AppColors.background),
          const _Orb(
            alignment: Alignment(-0.82, -0.96),
            diameterFactor: 1.1,
            color: AppColors.orbLightSky,
            alpha: 0.20,
          ),
          const _Orb(
            alignment: Alignment(0.92, 0.92),
            diameterFactor: 1.0,
            color: AppColors.orbLightMint,
            alpha: 0.13,
          ),
          child,
        ],
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppColors.auroraCanvasTop,
                AppColors.auroraCanvasMid,
                AppColors.auroraCanvasBottom,
              ],
            ),
          ),
        ),
        _Orb(
          alignment: const Alignment(-1.2, -0.9),
          diameterFactor: 0.9,
          color: GlassTokens.orbColors[0],
          alpha: GlassTokens.orbAlphaDark[0],
        ),
        _Orb(
          alignment: const Alignment(1.3, -0.2),
          diameterFactor: 0.75,
          color: GlassTokens.orbColors[1],
          alpha: GlassTokens.orbAlphaDark[1],
        ),
        _Orb(
          alignment: const Alignment(-0.6, 1.2),
          diameterFactor: 0.8,
          color: GlassTokens.orbColors[2],
          alpha: GlassTokens.orbAlphaDark[2],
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
