import 'gesture_models.dart';

abstract class GestureRepository {
  Future<GestureCatalog> getCatalog();

  Future<HomeGestureShortcuts> getShortcuts(String homeId);

  /// Devices (with the default-device flag), scenes and device groups of the home.
  Future<GestureTargets> getTargets(String homeId);

  /// Replaces every shortcut of the home. An empty list removes them all.
  Future<HomeGestureShortcuts> saveShortcuts({
    required String homeId,
    required List<GestureShortcut> shortcuts,
  });

  Future<HomeGestureShortcuts> resetShortcuts(String homeId);
}
