import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Token cho toàn bộ hiệu ứng kính (glassmorphism trên nền mesh pastel).
///
/// Mọi giá trị blur / opacity / gradient viền / glow của các thẻ kính
/// đều lấy từ đây — cấm hardcode trong screen.
abstract final class GlassTokens {
  // ── Blur sigma ────────────────────────────────────────────────────
  static const blurSm = 12.0;
  static const blurMd = 22.0;
  static const blurLg = 30.0;

  // ── Fill (màu nền của tấm kính) ───────────────────────────────────
  static const fillDark = Color(0x14FFFFFF); // white 8%
  static const fillDarkActive = Color(0x24FFFFFF); // white 14%
  static const fillLight = Color(0x5CFFFFFF); // white 36% — thấy rõ nền màu
  static const fillLightActive = Color(0x8CFFFFFF); // white 55%

  static Color fill(Brightness brightness, {bool active = false}) {
    return brightness == Brightness.dark
        ? (active ? fillDarkActive : fillDark)
        : (active ? fillLightActive : fillLight);
  }

  // ── Viền gradient (bắt sáng cạnh trên-trái) ──────────────────────
  static const borderWidth = 1.0;

  static Gradient borderGradient(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: isDark
          ? [const Color(0x33FFFFFF), const Color(0x0AFFFFFF)]
          : [const Color(0xF2FFFFFF), const Color(0x40FFFFFF)],
    );
  }

  static Color borderSolid(Brightness brightness, {bool active = false}) {
    final isDark = brightness == Brightness.dark;
    if (isDark) {
      return active ? const Color(0x66FFFFFF) : const Color(0x24FFFFFF);
    }
    return active ? const Color(0x661B1B1F) : const Color(0xCCFFFFFF);
  }

  // ── Glow ─────────────────────────────────────────────────────────
  static List<BoxShadow> glow(Color color, {double intensity = 1}) => [
    BoxShadow(
      color: color.withValues(alpha: 0.28 * intensity),
      blurRadius: 26,
      offset: const Offset(0, 10),
    ),
  ];

  /// Bóng rất mềm — thẻ trắng "nổi" nhẹ trên nền xám.
  static const List<BoxShadow> shadowSoft = [
    BoxShadow(color: Color(0x12000000), blurRadius: 30, offset: Offset(0, 12)),
    BoxShadow(color: Color(0x08000000), blurRadius: 6, offset: Offset(0, 2)),
  ];

  // ── Ambient orbs (đặt sau lớp kính, do AmbientBackground vẽ) ─────
  static const orbBlur = 90.0;
  static const orbAlphaDark = [0.14, 0.10, 0.08];
  static const orbAlphaLight = [0.55, 0.10, 0.35];
  static const orbColors = [
    Color(0xFFFFFFFF),
    AppColors.orbWarm,
    Color(0xFFFFFFFF),
  ];

  // ── Motion ───────────────────────────────────────────────────────
  static const curve = Curves.easeOutCubic;
  static const durationFast = Duration(milliseconds: 200);
  static const durationMed = Duration(milliseconds: 280);
  static const durationSlow = Duration(milliseconds: 350);
  static const pressedScale = 0.97;
}
