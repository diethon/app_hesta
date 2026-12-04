import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/gesture_models.dart';

/// Biểu tượng bàn tay vẽ ĐÚNG cử chỉ: ngón nào duỗi thì vẽ duỗi, ngón nào gập thì
/// chỉ còn đốt ngón (vd. "Hai ngón / chữ V" = ngón trỏ + ngón giữa). Bộ icon
/// Material không có bàn tay 2, 3, 4 ngón nên tự vẽ.
///
/// Tay trái vẽ đối xứng gương với tay phải. Cử chỉ kết hợp `FIST+PINKY_UP`
/// vẽ 2 bàn tay (trái + phải). Cử chỉ động (vuốt, xoay, vẫy...) dùng icon có sẵn.
class GestureGlyph extends StatelessWidget {
  const GestureGlyph({
    required this.gesture,
    this.hand = kHandRight,
    this.size = 24,
    this.color,
    super.key,
  });

  final String gesture;

  /// RIGHT / LEFT / BOTH / COMBO.
  final String hand;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = color ?? theme.colorScheme.primary;
    final combo = splitCombo(gesture);
    if (combo != null) {
      final small = size * 0.78;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureGlyph(
            gesture: combo.$1,
            hand: kHandLeft,
            size: small,
            color: tint,
          ),
          GestureGlyph(gesture: combo.$2, size: small, color: tint),
        ],
      );
    }
    final pose = _poses[gesture];
    if (pose == null) {
      return Icon(
        _dynamicIcons[gesture] ?? Icons.front_hand_outlined,
        size: size,
        color: tint,
      );
    }
    Widget glyph = CustomPaint(
      size: Size.square(size),
      painter: _HandPainter(
        pose: pose,
        color: tint,
        gap: theme.colorScheme.surface,
      ),
    );
    if (hand == kHandLeft) {
      glyph = Transform.flip(flipX: true, child: glyph);
    }
    return Semantics(label: gesture, child: glyph);
  }

  /// Cử chỉ động / hai tay: icon Material gần nghĩa nhất.
  static const _dynamicIcons = <String, IconData>{
    'SWIPE_LEFT': Icons.swipe_left_rounded,
    'SWIPE_RIGHT': Icons.swipe_right_rounded,
    'MOVE_UP': Icons.swipe_up_rounded,
    'MOVE_DOWN': Icons.swipe_down_rounded,
    'PUSH_FORWARD': Icons.front_hand_rounded,
    'PULL_BACK': Icons.back_hand_rounded,
    'WAVE': Icons.waving_hand_rounded,
    'DOUBLE_WAVE': Icons.waving_hand_rounded,
    'CIRCLE_CW': Icons.rotate_right_rounded,
    'CIRCLE_CCW': Icons.rotate_left_rounded,
    'HANDS_APART': Icons.open_in_full_rounded,
    'HANDS_TOGETHER': Icons.close_fullscreen_rounded,
    'HAND_HEART': Icons.volunteer_activism_rounded,
  };

  static const _poses = <String, _HandPose>{
    'OPEN_PALM': _HandPose(
      thumb: _Thumb.out,
      fingers: [true, true, true, true],
    ),
    'FIST': _HandPose(
      thumb: _Thumb.folded,
      fingers: [false, false, false, false],
    ),
    'POINTING': _HandPose(
      thumb: _Thumb.folded,
      fingers: [true, false, false, false],
    ),
    'TWO_FINGERS': _HandPose(
      thumb: _Thumb.folded,
      fingers: [true, true, false, false],
      spread: true,
    ),
    'THREE_FINGERS': _HandPose(
      thumb: _Thumb.folded,
      fingers: [true, true, true, false],
    ),
    'FOUR_FINGERS': _HandPose(
      thumb: _Thumb.folded,
      fingers: [true, true, true, true],
    ),
    'PINKY_UP': _HandPose(
      thumb: _Thumb.folded,
      fingers: [false, false, false, true],
    ),
    'SHAKA': _HandPose(thumb: _Thumb.out, fingers: [false, false, false, true]),
    'ROCK': _HandPose(
      thumb: _Thumb.folded,
      fingers: [true, false, false, true],
    ),
    'ILOVEYOU': _HandPose(
      thumb: _Thumb.out,
      fingers: [true, false, false, true],
    ),
    'FINGER_GUN': _HandPose(
      thumb: _Thumb.side,
      fingers: [true, false, false, false],
    ),
    'PINCH': _HandPose(
      thumb: _Thumb.pinch,
      fingers: [true, false, false, false],
      shortIndex: true,
    ),
    'OK_SIGN': _HandPose(
      thumb: _Thumb.ring,
      fingers: [false, true, true, true],
    ),
    'THUMBS_UP': _HandPose(
      thumb: _Thumb.up,
      fingers: [false, false, false, false],
    ),
    'THUMBS_DOWN': _HandPose(
      thumb: _Thumb.up,
      fingers: [false, false, false, false],
      turns: 2,
    ),
    'THUMB_LEFT': _HandPose(
      thumb: _Thumb.up,
      fingers: [false, false, false, false],
      turns: 3,
    ),
    'THUMB_RIGHT': _HandPose(
      thumb: _Thumb.up,
      fingers: [false, false, false, false],
      turns: 1,
    ),
  };
}

enum _Thumb { folded, out, side, up, pinch, ring }

class _HandPose {
  const _HandPose({
    required this.thumb,
    required this.fingers,
    this.spread = false,
    this.shortIndex = false,
    this.turns = 0,
  });

  final _Thumb thumb;

  /// Trỏ, giữa, áp út, út: true = duỗi.
  final List<bool> fingers;

  /// Chữ V: ngón trỏ và ngón giữa tách ra.
  final bool spread;
  final bool shortIndex;

  /// Xoay cả bàn tay theo bội số 90° (ngón cái xuống / trái / phải).
  final int turns;
}

/// Vẽ trong hệ toạ độ 0..1; các phần tách nhau bằng đường viền màu nền.
class _HandPainter extends CustomPainter {
  _HandPainter({required this.pose, required this.color, required this.gap});

  final _HandPose pose;
  final Color color;
  final Color gap;

  static const _xs = [0.335, 0.475, 0.615, 0.745];
  static const _ws = [0.135, 0.14, 0.135, 0.12];
  static const _tops = [0.13, 0.07, 0.11, 0.22];

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    canvas.save();
    canvas.scale(s);
    if (pose.turns != 0) {
      canvas
        ..translate(0.5, 0.5)
        ..rotate(pose.turns * math.pi / 2)
        ..translate(-0.5, -0.5);
    }
    final fill = Paint()
      ..color = color
      ..isAntiAlias = true;
    final edge = Paint()
      ..color = gap
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.03
      ..isAntiAlias = true;

    // Ngón tay (vẽ trước, lòng bàn tay phủ lên gốc ngón).
    for (var i = 0; i < 4; i++) {
      final extended = pose.fingers[i];
      var top = extended ? _tops[i] : 0.41;
      if (i == 0 && pose.shortIndex && extended) top = 0.3;
      var cx = _xs[i];
      var angle = 0.0;
      if (pose.spread && extended) {
        cx += i == 0 ? -0.03 : 0.035;
        angle = i == 0 ? -0.2 : 0.2;
      }
      final w = _ws[i];
      final rect = RRect.fromLTRBR(
        cx - w / 2,
        top,
        cx + w / 2,
        0.66,
        Radius.circular(w / 2),
      );
      canvas.save();
      if (angle != 0) {
        canvas
          ..translate(cx, 0.62)
          ..rotate(angle)
          ..translate(-cx, -0.62);
      }
      canvas
        ..drawRRect(rect, fill)
        ..drawRRect(rect, edge);
      canvas.restore();
    }

    // Lòng bàn tay.
    final palm = RRect.fromLTRBR(
      0.26,
      0.5,
      0.8,
      0.95,
      const Radius.circular(0.14),
    );
    canvas.drawRRect(palm, fill);

    // Ngón cái.
    void capsule(Offset a, Offset b, double width) {
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy);
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true;
      canvas
        ..drawPath(
          path,
          stroke
            ..color = gap
            ..strokeWidth = width + 0.09,
        )
        ..drawPath(
          path,
          stroke
            ..color = color
            ..strokeWidth = width,
        );
    }

    switch (pose.thumb) {
      case _Thumb.folded:
        capsule(const Offset(0.33, 0.7), const Offset(0.58, 0.7), 0.12);
      case _Thumb.out:
        capsule(const Offset(0.3, 0.8), const Offset(0.1, 0.5), 0.13);
      case _Thumb.side:
        capsule(const Offset(0.3, 0.74), const Offset(0.06, 0.6), 0.13);
      case _Thumb.up:
        capsule(const Offset(0.27, 0.66), const Offset(0.27, 0.1), 0.14);
      case _Thumb.pinch:
        capsule(const Offset(0.3, 0.8), const Offset(0.2, 0.36), 0.12);
      case _Thumb.ring:
        // Ngón cái chạm ngón trỏ thành vòng tròn "OK".
        canvas.drawCircle(
          const Offset(0.27, 0.42),
          0.12,
          Paint()
            ..color = gap
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.14
            ..isAntiAlias = true,
        );
        canvas.drawCircle(
          const Offset(0.27, 0.42),
          0.12,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.08
            ..isAntiAlias = true,
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HandPainter old) =>
      old.pose != pose || old.color != color || old.gap != gap;
}
