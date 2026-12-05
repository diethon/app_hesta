import 'package:flutter/material.dart';

/// Bảng màu "Soft Studio": nền xám ấm sáng, thẻ trắng mờ như kính sữa,
/// một accent cam duy nhất cho trạng thái đang bật / hành động chính,
/// và mực đen than cho chữ + phần tử active (nav, nút chính).
abstract final class AppColors {
  // ── Brand ─────────────────────────────────────────────────────────
  /// Accent chính = mực đen — trạng thái ON, slider, nút nguồn, nút chính.
  static const primary = Color(0xFF1B1B1F);
  static const primaryContainer = Color(0xFF45454D);
  static const primarySoft = Color(0xFFE4E4E8);

  /// Quầng sáng ấm cho thiết bị phát sáng (đèn, TV) — chỉ dùng làm glow,
  /// không dùng cho nút / icon.
  static const lightGlow = Color(0xFFFFB24D);

  /// Mực đen than: chữ chính, nav item active, nút CTA.
  static const ink = Color(0xFF1B1B1F);
  static const ink10 = Color(0x1A1B1B1F);
  static const ink24 = Color(0x3D1B1B1F);
  static const ink38 = Color(0x611B1B1F);
  static const ink54 = Color(0x8A1B1B1F);
  static const ink60 = Color(0x991B1B1F);
  static const ink70 = Color(0xB31B1B1F);

  static const secondary = Color(0xFF2F9E5B);
  static const success = Color(0xFF2FB463);
  static const warning = Color(0xFFF59E0B);
  static const tertiary = Color(0xFF8A5A2B);
  static const tertiaryContainer = Color(0xFFB07A45);
  static const error = Color(0xFFD93A3A);

  // ── Surfaces (light) ──────────────────────────────────────────────
  static const background = Color(0xFFEDEDEB);
  static const surface = Color(0xFFF6F6F4);
  static const surfaceContainerLowest = Color(0xFFFFFFFF);
  static const surfaceContainerLow = Color(0xFFF7F7F5);
  static const surfaceContainer = Color(0xFFF0F0EE);
  static const surfaceContainerHigh = Color(0xFFE8E8E6);
  static const surfaceContainerHighest = Color(0xFFE1E1DF);
  static const onSurface = ink;
  static const onSurfaceVariant = Color(0xFF5C5C63);
  static const outline = Color(0xFF8E8E95);
  static const outlineVariant = Color(0xFFD9D9DC);
  static const darkBackground = Color(0xFF111113);
  static const darkSurface = Color(0xFF1C1C1F);

  // ── Tên token cũ (giữ để mọi màn hiện có vẫn biên dịch) ─────────────
  /// Accent chính — đồng bộ với [primary] (đen).
  static const auroraAccent = primary;

  /// Trạng thái an toàn / online.
  static const auroraMint = Color(0xFF2FB463);
  static const auroraMintOnLight = Color(0xFF23984F);

  static const auroraWarning = Color(0xFFF5A524);
  static const auroraError = Color(0xFFE5484D);

  /// Canvas tối (dark theme).
  static const auroraCanvasTop = Color(0xFF111113);
  static const auroraCanvasMid = Color(0xFF17171A);
  static const auroraCanvasBottom = Color(0xFF141416);

  /// Canvas sáng — xám ấm như studio chụp sản phẩm.
  static const auroraCanvasTopLight = Color(0xFFE9E9E7);
  static const auroraCanvasBottomLight = Color(0xFFF3F3F1);

  /// Orb ambient — nay là quầng sáng ấm rất nhẹ.
  static const orbAzure = Color(0xFF6E9BD8);
  static const orbViolet = Color(0xFF9C7BD9);
  static const orbTeal = Color(0xFF3FB6A8);
  static const orbWarm = Color(0xFFFFC58F);

  /// Nền "mesh" giống web (frontend_hesta `dashboard.css`: --bg-base,
  /// --mesh-1/2/3). Light: xanh dương nhạt, be ấm, xanh bạc hà.
  static const meshBaseLight = Color(0xFFEEF2F7);
  static const meshBlueLight = Color(0xFFDCE8FF);
  static const meshPeachLight = Color(0xFFF6E9DA);
  static const meshMintLight = Color(0xFFE4F3EE);

  /// Dark: nền gần đen + quầng xanh navy, tím, xanh rêu.
  static const meshBaseDark = Color(0xFF0B0F17);
  static const meshBlueDark = Color(0x591E3A8A); // rgba(30,58,138,.35)
  static const meshPurpleDark = Color(0x40581C87); // rgba(88,28,135,.25)
  static const meshGreenDark = Color(0x40064E3B); // rgba(6,78,59,.25)

  /// Chữ trên nền tối.
  static const onDark = Color(0xFFF4F4F2);
  static const onDarkMuted = Color(0xFFB4B4BA);
  static const onDarkFaint = Color(0xFF75757C);
}
