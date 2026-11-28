abstract final class AppSpacing {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;
  static const screen = 24.0;

  /// Khoảng trống dưới cùng để nội dung không bị bottom nav (điện thoại)
  /// che. Trên tablet nav nằm ở rail bên trái nên chỉ còn là đệm đáy.
  static const navClearance = 108.0;

  /// Breakpoint chuyển sang bố cục tablet (rail trái + lưới nhiều cột).
  static const tabletBreakpoint = 720.0;

  /// Chiều rộng rail điều hướng bên trái trên tablet.
  static const railWidth = 96.0;
}
