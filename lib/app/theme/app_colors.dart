import 'package:flutter/material.dart';

/// Bảng màu sáng HESTA theo token trong frontend_hesta/src/index.css.
abstract final class AppColors {
  // ── Brand ─────────────────────────────────────────────────────────
  /// Xanh đậm cho chữ và biểu tượng trên nền sáng.
  static const primary = Color(0xFF176586);
  static const primaryFill = Color(0xFF5BC0EB);
  static const onPrimaryFill = Color(0xFF193649);
  static const primarySoft = Color(0xFFCDEFFA);
  static const primaryContainer = primarySoft;

  /// Quầng sáng ấm cho thiết bị phát sáng (đèn, TV) — chỉ dùng làm glow,
  /// không dùng cho nút / icon.
  static const lightGlow = Color(0xFFFFB24D);

  /// Chữ chính và các mức trong suốt dùng cho bề mặt phụ.
  static const ink = Color(0xFF3A4A5A);
  static const ink10 = Color(0x1A3A4A5A);
  static const ink24 = Color(0x3D3A4A5A);
  static const ink38 = Color(0x613A4A5A);
  static const ink54 = Color(0x8A3A4A5A);
  static const ink60 = Color(0x993A4A5A);
  static const ink70 = Color(0xB33A4A5A);

  static const secondary = Color(0xFF7BDCB5);
  static const success = Color(0xFF6EDFA3);
  static const successSoft = Color(0xFFE8FAF0);
  static const warning = Color(0xFF8A4B0C);
  static const tertiary = Color(0xFF8A5A2B);
  static const tertiaryContainer = Color(0xFFB07A45);
  static const error = Color(0xFFAB3138);
  static const errorSoft = Color(0xFFFFF0F0);
  static const off = Color(0xFFD6E4EC);
  static const offSoft = Color(0xFFF4F8FB);

  // ── Surfaces (light) ──────────────────────────────────────────────
  static const background = Color(0xFFF8FCFF);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceContainerLowest = surface;
  static const surfaceContainerLow = Color(0xFFEEF7FB);
  static const surfaceContainer = offSoft;
  static const surfaceContainerHigh = Color(0xFFDFF1F8);
  static const surfaceContainerHighest = off;
  static const onSurface = ink;
  static const onSurfaceVariant = Color(0xFF5F7084);
  static const outline = Color(0xFF7A93A6);
  static const outlineVariant = Color(0xFFDCEAF2);
  static const darkBackground = Color(0xFF111113);
  static const darkSurface = Color(0xFF1C1C1F);

  // ── Tên token cũ (giữ để mọi màn hiện có vẫn biên dịch) ─────────────
  /// Accent chính đồng bộ với [primary].
  static const auroraAccent = primary;

  /// Trạng thái an toàn / online.
  static const auroraMint = auroraMintOnLight;
  static const auroraMintOnLight = Color(0xFF176245);

  static const auroraWarning = warning;
  static const auroraError = error;

  /// Canvas tối (dark theme).
  static const auroraCanvasTop = Color(0xFF111113);
  static const auroraCanvasMid = Color(0xFF17171A);
  static const auroraCanvasBottom = Color(0xFF141416);

  /// Canvas sáng.
  static const auroraCanvasTopLight = background;
  static const auroraCanvasBottomLight = background;

  /// Orb ambient — nay là quầng sáng ấm rất nhẹ.
  static const orbAzure = Color(0xFF6E9BD8);
  static const orbViolet = Color(0xFF9C7BD9);
  static const orbTeal = Color(0xFF3FB6A8);
  static const orbWarm = Color(0xFFFFC58F);

  /// Quầng màu trên nền sáng.
  static const orbLightSky = Color(0xFF8ED8F8);
  static const orbLightMint = secondary;

  /// Chữ trên nền tối.
  static const onDark = Color(0xFFF4F4F2);
  static const onDarkMuted = Color(0xFFB4B4BA);
  static const onDarkFaint = Color(0xFF75757C);
}
