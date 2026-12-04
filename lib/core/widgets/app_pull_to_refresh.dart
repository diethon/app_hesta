import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_colors.dart';
import '../refresh/app_data_refresh.dart';

/// Kéo trang xuống khi đã ở đầu trang để tải lại, với hiệu ứng kính tinh tế:
///
/// 1. Kéo: một vòng kính mờ trượt xuống theo tay, vòng tiến trình đầy dần, mũi tên xoay ngược lên
///    (rung nhẹ) khi đã đủ để tải lại.
/// 2. Thả: vòng gradient quay mượt trong lúc tải.
/// 3. Xong: vòng khép kín màu xanh + dấu tích, rồi thu nhỏ trượt lên biến mất.
///
/// [AppPullToRefresh.global] đặt một lần ở gốc app (`MaterialApp.builder`): áp dụng cho mọi trang cuộn
/// dọc (bỏ qua dialog / bottom sheet / danh sách ngang / danh sách đảo chiều như khung chat) và làm mới
/// mọi dữ liệu đang hiển thị ([refreshAppData]).
///
/// Dùng [AppPullToRefresh] trực tiếp quanh một danh sách khi màn cần cách tải lại riêng ([onRefresh]);
/// bản cục bộ giữ cử chỉ lại nên bản toàn app không chạy thêm lần nữa.
class AppPullToRefresh extends StatefulWidget {
  const AppPullToRefresh({required this.child, this.onRefresh, super.key})
    : global = false;

  const AppPullToRefresh.global({required this.child, super.key})
    : onRefresh = null,
      global = true;

  final Widget child;

  /// null: làm mới mọi dữ liệu đang dùng ([refreshAppData]).
  final Future<void> Function()? onRefresh;
  final bool global;

  @override
  State<AppPullToRefresh> createState() => _AppPullToRefreshState();
}

enum _Phase { idle, dragging, armed, refreshing, done, closing }

class _AppPullToRefreshState extends State<AppPullToRefresh>
    with TickerProviderStateMixin {
  /// Quãng kéo quá đầu trang (px) để tải lại.
  static const _threshold = 84.0;
  static const _size = 42.0;

  /// Vị trí vòng khi đang tải: cách mép trên vùng nội dung.
  static const _rest = 20.0;
  static const _minSpin = Duration(milliseconds: 800);

  final _stackKey = GlobalKey();

  /// 0 = ẩn hẳn, 1 = đủ để tải / vị trí khi đang tải, tới 1.4 khi kéo quá.
  late final AnimationController _pull;
  late final AnimationController _spin;
  late final AnimationController _done;

  @override
  void initState() {
    super.initState();
    _pull = AnimationController(vsync: this, upperBound: 1.4);
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    // 0 -> 0.65: vòng khép kín + dấu tích bật ra; phần còn lại: dừng ngắm một chút trước khi thu lên.
    _done = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
  }

  _Phase _phase = _Phase.idle;
  double _drag = 0;

  /// Vùng của danh sách đang kéo, theo toạ độ của widget này (để vòng nằm giữa nội dung, không lệch
  /// sang thanh điều hướng bên trái trên tablet).
  Rect? _area;

  bool get _isPulling => _phase == _Phase.dragging || _phase == _Phase.armed;

  @override
  void dispose() {
    _pull.dispose();
    _spin.dispose();
    _done.dispose();
    super.dispose();
  }

  bool _accepts(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n.metrics.axisDirection != AxisDirection.down) return false;
    if (widget.global) {
      final ctx = n.context;
      if (ctx == null) return false;
      // Chỉ trang chính; dialog / bottom sheet / menu có danh sách riêng thì bỏ qua.
      final route = ModalRoute.of(ctx);
      if (route != null && (route is! PageRoute || !route.isCurrent)) {
        return false;
      }
    }
    return true;
  }

  bool _onScroll(ScrollNotification n) {
    if (!_accepts(n)) return false;
    final m = n.metrics;
    switch (n) {
      case ScrollStartNotification(dragDetails: _?)
          when _phase == _Phase.idle && m.extentBefore == 0:
        _begin(n);
      case ScrollUpdateNotification() when _isPulling:
        if (n.dragDetails == null) {
          _release(); // đã thả tay, danh sách đang tự trôi / bật về
        } else if (m.pixels < m.minScrollExtent) {
          _setDrag(
            m.minScrollExtent - m.pixels,
          ); // kiểu iOS: danh sách nảy xuống
        } else if (_drag > 0 && (n.scrollDelta ?? 0) > 0) {
          _setDrag(math.max(0, _drag - n.scrollDelta!)); // kéo ngược lên
        } else if (_drag == 0 && m.extentBefore > 0) {
          _reset(); // cuộn xuống đọc tiếp, không phải kéo để tải lại
        }
      case OverscrollNotification(dragDetails: _?) when _isPulling:
        _setDrag(
          math.max(0, _drag - n.overscroll),
        ); // kiểu Android: kéo quá đầu trang
      case ScrollEndNotification() when _isPulling:
        _release();
      default:
        break;
    }
    // Bản cục bộ giữ cử chỉ lại để bản toàn app không xử lý thêm lần nữa.
    return !widget.global;
  }

  bool _onIndicator(OverscrollIndicatorNotification n) {
    // Đang kéo để tải lại: ẩn hiệu ứng kéo giãn / phát sáng mặc định ở đầu danh sách.
    if (n.leading && n.depth == 0 && _isPulling) {
      n.disallowIndicator();
      return !widget.global;
    }
    return false;
  }

  void _begin(ScrollNotification n) {
    _drag = 0;
    _area = _areaOf(n.context);
    _pull.value = 0;
    setState(() => _phase = _Phase.dragging);
  }

  Rect? _areaOf(BuildContext? ctx) {
    final box = ctx?.findRenderObject();
    final stack = _stackKey.currentContext?.findRenderObject();
    if (box is! RenderBox || stack is! RenderBox || !box.hasSize) return null;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: stack);
    return topLeft & box.size;
  }

  void _setDrag(double value) {
    _drag = value;
    final pull = value / _threshold;
    _pull.value = math.min(pull, _pull.upperBound);
    final armed = pull >= 1;
    if (armed != (_phase == _Phase.armed)) {
      if (armed) unawaited(HapticFeedback.lightImpact());
      setState(() => _phase = armed ? _Phase.armed : _Phase.dragging);
    }
  }

  void _release() {
    if (_phase == _Phase.armed) {
      unawaited(_refresh());
    } else {
      unawaited(_close(fast: true));
    }
  }

  void _reset() {
    _drag = 0;
    _pull.value = 0;
    setState(() => _phase = _Phase.idle);
  }

  Future<void> _close({bool fast = false}) async {
    setState(() => _phase = _Phase.closing);
    await _pull.animateTo(
      0,
      duration: Duration(milliseconds: fast ? 200 : 340),
      curve: Curves.easeInCubic,
    );
    if (mounted && _phase == _Phase.closing) {
      setState(() => _phase = _Phase.idle);
    }
  }

  Future<void> _refresh() async {
    setState(() => _phase = _Phase.refreshing);
    unawaited(
      _pull.animateTo(
        1,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      ),
    );
    unawaited(_spin.repeat());
    final started = DateTime.now();
    try {
      final custom = widget.onRefresh;
      if (custom != null) {
        await custom();
      } else {
        await refreshAppData(ProviderScope.containerOf(context, listen: false));
      }
    } catch (_) {
      // Lỗi tải: các màn tự hiện lỗi của mình; hiệu ứng vẫn kết thúc gọn.
    }
    final elapsed = DateTime.now().difference(started);
    if (elapsed < _minSpin) await Future<void>.delayed(_minSpin - elapsed);
    if (!mounted) return;
    _spin.stop();
    unawaited(HapticFeedback.selectionClick());
    setState(() => _phase = _Phase.done);
    await _done.forward(from: 0);
    if (!mounted) return;
    await _close();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<OverscrollIndicatorNotification>(
      onNotification: _onIndicator,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: Stack(
          key: _stackKey,
          children: [
            widget.child,
            if (_phase != _Phase.idle)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_pull, _spin, _done]),
                    builder: (context, _) => _buildIndicator(context),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildIndicator(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final area = _area ?? Offset.zero & size;
    final topInset = MediaQuery.paddingOf(context).top;
    final pull = _pull.value;
    final shown = Curves.easeOutCubic.transform(pull.clamp(0.0, 1.0));
    // Kéo quá ngưỡng: đi thêm chút ít (càng kéo càng nặng tay).
    final extra = pull > 1
        ? 26 * Curves.easeOut.transform((pull - 1) / 0.4)
        : 0;
    final top =
        math.max(area.top, topInset) +
        lerpDouble(-_size - 8, _rest, shown)! +
        extra;
    final closing = _phase == _Phase.closing || _phase == _Phase.done;
    final scale = closing
        ? 0.6 + 0.4 * shown
        : 0.55 + 0.45 * Curves.easeOutBack.transform(pull.clamp(0.0, 1.0));
    final opacity = (shown * 1.5).clamp(0.0, 1.0);

    return Stack(
      children: [
        Positioned(
          top: top,
          left: area.center.dx - _size / 2,
          child: Opacity(
            opacity: opacity,
            child: Transform.scale(scale: scale, child: _bubble(context, pull)),
          ),
        ),
      ],
    );
  }

  Widget _bubble(BuildContext context, double pull) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    const mint = AppColors.auroraMintOnLight;
    final isDark = theme.brightness == Brightness.dark;
    final armed =
        _phase == _Phase.armed ||
        _phase == _Phase.refreshing ||
        _phase == _Phase.done;
    final done = _phase == _Phase.done;
    final refreshing = _phase == _Phase.refreshing;
    final doneStep = (_done.value / 0.65).clamp(0.0, 1.0);
    final doneT = Curves.easeOutCubic.transform(doneStep);

    final Widget center;
    if (done) {
      center = Transform.scale(
        scale: Curves.elasticOut.transform(doneStep).clamp(0.0, 1.2),
        child: const Icon(Icons.check_rounded, size: 20, color: mint),
      );
    } else if (refreshing) {
      // Chấm nhỏ "thở" ở giữa trong lúc tải.
      final breath = 0.5 + 0.5 * math.sin(_spin.value * 2 * math.pi);
      center = Container(
        width: 5 + 2 * breath,
        height: 5 + 2 * breath,
        decoration: BoxDecoration(
          color: primary.withValues(alpha: 0.55 + 0.35 * breath),
          shape: BoxShape.circle,
        ),
      );
    } else {
      center = AnimatedRotation(
        turns: armed ? 0.5 : 0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: Icon(
          Icons.arrow_downward_rounded,
          size: 18,
          color: armed
              ? primary
              : theme.colorScheme.onSurface.withValues(alpha: 0.45),
        ),
      );
    }

    return Container(
      width: _size,
      height: _size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: (done ? mint : primary).withValues(
              alpha: armed ? 0.22 : 0.10,
            ),
            blurRadius: armed ? 18 : 10,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : Colors.white.withValues(alpha: 0.74),
              border: Border.all(
                color: Colors.white.withValues(alpha: isDark ? 0.18 : 0.9),
              ),
            ),
            child: CustomPaint(
              painter: _RingPainter(
                progress: pull.clamp(0.0, 1.0),
                spinning: refreshing,
                rotation: _spin.value,
                doneProgress: done ? doneT : 0,
                color: primary,
                doneColor: mint,
                track: theme.colorScheme.onSurface.withValues(alpha: 0.08),
              ),
              child: Center(child: center),
            ),
          ),
        ),
      ),
    );
  }
}

/// Vòng tiến trình: đầy dần khi kéo, cung gradient quay khi tải, khép kín màu xanh khi xong.
class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.spinning,
    required this.rotation,
    required this.doneProgress,
    required this.color,
    required this.doneColor,
    required this.track,
  });

  final double progress;
  final bool spinning;
  final double rotation;
  final double doneProgress;
  final Color color;
  final Color doneColor;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 2.6;
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 6;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, Paint.from(base)..color = track);

    if (doneProgress > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * doneProgress,
        false,
        Paint.from(base)..color = Color.lerp(color, doneColor, doneProgress)!,
      );
      return;
    }
    if (spinning) {
      final start = rotation * 2 * math.pi;
      const sweep = math.pi * 1.25;
      final paint = Paint.from(base)
        ..shader = SweepGradient(
          colors: [color.withValues(alpha: 0), color],
          stops: const [0, 1],
          endAngle: sweep,
          transform: GradientRotation(start),
        ).createShader(rect);
      canvas.drawArc(rect, start, sweep, false, paint);
      return;
    }
    if (progress > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        Paint.from(base)
          ..color = color.withValues(alpha: 0.35 + 0.65 * progress),
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress ||
      old.spinning != spinning ||
      old.rotation != rotation ||
      old.doneProgress != doneProgress ||
      old.color != color;
}

/// Mọi danh sách dọc luôn kéo được (kể cả khi nội dung ngắn hơn màn hình) để kéo-tải-lại chạy ở
/// mọi trang. Danh sách ngang / ô nhập chữ giữ nguyên hành vi cũ.
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      _VerticalAlwaysScrollable(parent: super.getScrollPhysics(context));
}

class _VerticalAlwaysScrollable extends ScrollPhysics {
  const _VerticalAlwaysScrollable({super.parent});

  @override
  _VerticalAlwaysScrollable applyTo(ScrollPhysics? ancestor) =>
      _VerticalAlwaysScrollable(parent: buildParent(ancestor));

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) =>
      position.axis == Axis.vertical || super.shouldAcceptUserOffset(position);
}
