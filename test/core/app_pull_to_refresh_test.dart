import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syna/core/widgets/app_pull_to_refresh.dart';

int _loads = 0;

final _dataProvider = FutureProvider.autoDispose<int>((ref) async {
  await Future<void>.delayed(const Duration(milliseconds: 50));
  return ++_loads;
});

class _Page extends ConsumerWidget {
  const _Page({this.itemCount = 3});

  final int itemCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(_dataProvider).valueOrNull;
    return Scaffold(
      body: ListView(
        children: [
          Text('loads: $value'),
          for (var i = 0; i < itemCount; i++)
            SizedBox(height: 80, child: Text('item $i')),
        ],
      ),
    );
  }
}

Widget _app({int itemCount = 3}) => ProviderScope(
  child: MaterialApp(
    scrollBehavior: const AppScrollBehavior(),
    builder: (context, child) => AppPullToRefresh.global(child: child!),
    home: _Page(itemCount: itemCount),
  ),
);

void main() {
  setUp(() => _loads = 0);

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('kéo xuống ở đầu trang thì tải lại (${platform.name})', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      expect(find.text('loads: 1'), findsOneWidget);

      // Nội dung ngắn hơn màn hình vẫn kéo được; kéo đủ xa rồi thả.
      await tester.drag(find.text('item 0'), const Offset(0, 300));
      await tester.pump();
      // Chờ tải xong + hiệu ứng dấu tích + thu lên.
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('loads: 2'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('kéo ngắn thì không tải lại', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.drag(find.text('item 0'), const Offset(0, 30));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('loads: 1'), findsOneWidget);
  });

  testWidgets('cuộn đọc tiếp danh sách dài thì không tải lại', (tester) async {
    await tester.pumpWidget(_app(itemCount: 40));
    await tester.pumpAndSettle();
    await tester.drag(find.text('item 0'), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.drag(find.text('item 6'), const Offset(0, 200));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(_loads, 1);
  });

  testWidgets('kéo trong bottom sheet thì không tải lại trang', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    final ctx = tester.element(find.text('item 0'));
    unawaited(
      showModalBottomSheet<void>(
        context: ctx,
        builder: (_) => ListView(children: const [Text('sheet item')]),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.text('sheet item'), const Offset(0, 40));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(_loads, 1);
  });
}
