import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syna/core/widgets/studio.dart';

void main() {
  testWidgets('closeStudioScreen removes the screen, not the open alert', (
    tester,
  ) async {
    late BuildContext screenContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (ctx) {
                  screenContext = ctx;
                  return const Text('Chi tiết');
                },
              ),
            ),
            child: const Text('Mở'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();

    showStudioAlert(screenContext, 'Đã lưu quy tắc');
    await tester.pumpAndSettle();
    closeStudioScreen(screenContext);
    await tester.pumpAndSettle();

    expect(find.text('Chi tiết'), findsNothing);
    expect(find.text('Đã lưu quy tắc'), findsOneWidget);
    expect(find.text('Thành công'), findsOneWidget);

    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(find.text('Đã lưu quy tắc'), findsNothing);
    expect(find.text('Mở'), findsOneWidget);
  });
}
