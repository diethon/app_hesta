import 'package:flutter_test/flutter_test.dart';
import 'package:syna/features/scene/presentation/scene_editor_screen.dart';

void main() {
  final all = [for (var i = 0; i < 16; i++) 'i$i'];

  test('collapsed picker shows the first seven icons', () {
    expect(visibleSceneIcons(all, 'i2', expanded: false), all.take(7));
  });

  test('collapsed picker keeps a later selection visible', () {
    final shown = visibleSceneIcons(all, 'i12', expanded: false);
    expect(shown, hasLength(7));
    expect(shown.last, 'i12');
  });

  test('expanded picker shows every icon', () {
    expect(visibleSceneIcons(all, 'i12', expanded: true), all);
  });
}
