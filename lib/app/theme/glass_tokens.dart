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
  // Bản "đặc" — dùng cho ô nhập liệu / khối cần nền rõ (truyền tay).
  static const fillDark = Color(0x14FFFFFF); // white 8%
  static const fillDarkActive = Color(0x24FFFFFF); // white 14%
  static const fillLight = Color(0x5CFFFFFF); // white 36%
  static const fillLightActive = Color(0x8CFFFFFF); // white 55%

  // Kính card MẶC ĐỊNH cho mọi màn — mỏng để thấy rõ nền phía sau.
  // Muốn card trong hơn / đục hơn toàn app thì chỉnh ở đây.
  static const fillCardDark = Color(0x0AFFFFFF); // white 4%
  static const fillCardDarkActive = Color(0x1AFFFFFF); // white 10%
  static const fillCardLight = Color(0x29FFFFFF); // white 16%
  static const fillCardLightActive = Color(0x47FFFFFF); // white 28%

  /// Nhân với blur của card dùng fill mặc định (22 → ~12): blur nhẹ để
  /// nền xuyên qua thẻ. Thẻ truyền `fill` riêng (app bar, sheet…) giữ blur.
  static const blurCardFactor = 0.55;

  /// Blur ảnh nền full-bleed của màn chi tiết thiết bị.
  static const photoBackdropBlur = 4.0;

  // ── Lớp sương phủ trên ảnh nền (từ trên xuống dưới) ──────────────
  // Dùng chung cho nền mọi màn (AmbientBackground) và màn chi tiết thiết
  // bị. Tăng → nền trắng/mờ hơn, chữ dễ đọc hơn; giảm → ảnh rõ hơn.
  static const hazeStops = [0.0, 0.45, 1.0];
  static const hazeLight = [0.05, 0.12, 0.30];
  static const hazeDark = [0.20, 0.32, 0.50];

  /// Gradient sương phủ lên ảnh nền.
  static LinearGradient haze(Color base, {required bool isDark}) {
    final alphas = isDark ? hazeDark : hazeLight;
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: hazeStops,
      colors: [for (final a in alphas) base.withValues(alpha: a)],
    );
  }

  /// Fill mặc định của card kính.
  static Color fill(Brightness brightness, {bool active = false}) {
    return brightness == Brightness.dark
        ? (active ? fillCardDarkActive : fillCardDark)
        : (active ? fillCardLightActive : fillCardLight);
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
