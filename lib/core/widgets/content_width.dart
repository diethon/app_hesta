import 'package:flutter/widgets.dart';

/// Giới hạn bề rộng nội dung và căn giữa — tránh thẻ/list kéo dài hết
/// màn hình tablet ngang (2560px) khiến bố cục vỡ, khó đọc.
class ContentWidth extends StatelessWidget {
  const ContentWidth({required this.child, this.maxWidth = 920, super.key});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
