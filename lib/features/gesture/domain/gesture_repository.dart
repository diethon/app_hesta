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

  /// Idle timeout of gesture control, the 2-hand SHAKA start gesture (on / off), devices excluded from
  /// gesture control and the speaker announcements.
  Future<GestureSettings> getSettings(String homeId);

  /// Saves the given fields (null = keep). Disabling devices may remove shortcuts of devices that are
  /// no longer reachable by a shortcut: reload the shortcuts and targets afterwards.
  Future<GestureSettings> saveSettings({
    required String homeId,
    int? idleTimeoutSeconds,
    Set<String>? disabledDeviceIds,
    bool? speakerAnnouncements,
    bool? requireActivation,
  });
}
