import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';

/// Nền toàn màn hình đặt sau lớp kính, sao từ nền web (frontend_hesta
/// `.app-shell` + `.mesh-one/two/three`): một màu nền phẳng và ba quầng màu
/// tròn làm mờ rất mạnh (CSS `filter: blur(50–80px)`, `opacity: .85`) nên các
/// màu loang mềm vào nhau.
///
/// Light: nền #EEF2F7 + xanh dương nhạt (trên trái), be ấm (phải), bạc hà
/// (dưới). Dark: nền #0B0F17 + navy, tím, xanh rêu — đúng biến dark của web.
///
/// Vẽ tĩnh bằng một [CustomPainter] để không phá `pumpAndSettle` trong test.
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: _MeshPainter(isDark: isDark),
            child: const SizedBox.expand(),
          ),
        ),
        child,
      ],
    );
  }
}

/// Một quầng: tâm và đường kính tính theo tỉ lệ màn hình.
class _Mesh {
  const _Mesh(this.center, this.diameterFactor, this.light, this.dark);

  /// Tâm theo tỉ lệ (0..1) của chiều rộng / chiều cao.
  final Offset center;

  /// Đường kính theo cạnh ngắn của màn hình.
  final double diameterFactor;
  final Color light;
  final Color dark;
}

class _MeshPainter extends CustomPainter {
  const _MeshPainter({required this.isDark});

  final bool isDark;

  /// Vị trí quy đổi từ bố cục web trên desktop (1440×900): mesh-one ở trên,
  /// lệch trái; mesh-two tràn mép phải giữa màn; mesh-three tràn mép dưới.
  static const _meshes = [
    _Mesh(
      Offset(0.30, 0.06),
      1.25,
      AppColors.meshBlueLight,
      AppColors.meshBlueDark,
    ),
    _Mesh(
      Offset(0.98, 0.46),
      1.10,
      AppColors.meshPeachLight,
      AppColors.meshPurpleDark,
    ),
    _Mesh(
      Offset(0.42, 0.98),
      1.15,
      AppColors.meshMintLight,
      AppColors.meshGreenDark,
    ),
  ];

  /// Web `opacity: .85` trên mỗi quầng.
  static const _opacity = 0.85;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = isDark ? AppColors.meshBaseDark : AppColors.meshBaseLight,
    );
    final shortest = size.shortestSide;
    // Web mobile dùng blur(50px); quy theo cạnh ngắn để máy to/nhỏ trông
    // giống nhau.
    final sigma = shortest * 0.14;
    for (final m in _meshes) {
      final base = isDark ? m.dark : m.light;
      final paint = Paint()
        ..color = base.withValues(alpha: base.a * _opacity)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);
      canvas.drawCircle(
        Offset(m.center.dx * size.width, m.center.dy * size.height),
        shortest * m.diameterFactor / 2,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_MeshPainter oldDelegate) => oldDelegate.isDark != isDark;
}
