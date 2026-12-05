// Gesture AI domain models.
//
// Default gestures are fixed (left hand 1-5 fingers selects the device, right hand controls it).
// The home owner adds *shortcuts*: own gestures that select a specific device, run a scene or switch a
// device group on/off. A shortcut gesture is identified by who performs it and the gesture:
//   RIGHT:ROCK, LEFT:FIST            one hand (the left hand only has static gestures)
//   BOTH:HAND_HEART                  two-hand gesture
//   COMBO:FIST+PINKY_UP              left-hand + right-hand static gestures held together

const kHandRight = 'RIGHT';
const kHandLeft = 'LEFT';
const kHandBoth = 'BOTH';
const kHandCombo = 'COMBO';

/// What a shortcut's target refers to.
abstract final class GestureTargetKind {
  static const device = 'DEVICE';
  static const scene = 'SCENE';
  static const group = 'GROUP';
}

abstract final class GestureShortcutAction {
  static const selectDevice = 'SELECT_DEVICE';
  static const runScene = 'RUN_SCENE';
  static const groupOn = 'GROUP_ON';
  static const groupOff = 'GROUP_OFF';
}

String gestureKey(String hand, String gesture) => '$hand:$gesture';

String comboGesture(String left, String right) => '$left+$right';

/// "FIST+PINKY_UP" -> (FIST, PINKY_UP); null if it is not a combo.
(String, String)? splitCombo(String gesture) {
  final parts = gesture.split('+');
  if (parts.length != 2 || parts[0].isEmpty || parts[1].isEmpty) return null;
  return (parts[0], parts[1]);
}

class GestureDefinition {
  const GestureDefinition({
    required this.code,
    required this.nameVi,
    required this.descriptionVi,
    required this.category,
    this.sources = const [],
    this.reserved = false,
    this.reservedReason,
    this.hands = const [kHandRight],
  });

  final String code;
  final String nameVi;
  final String descriptionVi;
  final String category;
  final List<String> sources;
  final bool reserved;
  final String? reservedReason;

  /// RIGHT/LEFT (one-hand static), RIGHT (one-hand dynamic) or BOTH (two hands).
  final List<String> hands;

  bool get isStatic => category.startsWith('STATIC');
  bool get isStaticOneHand => category == 'STATIC_ONE_HAND';
}

class GestureDeviceType {
  const GestureDeviceType({
    required this.code,
    required this.nameVi,
    this.selectGesture,
  });

  final String code;
  final String nameVi;

  /// Left-hand gesture that selects this type (POINTING = 1 ngón ... OPEN_PALM = 5 ngón).
  final String? selectGesture;
}

/// One fixed default gesture. context: GLOBAL or the device type it applies to.
class DefaultGesture {
  const DefaultGesture({
    required this.context,
    required this.hand,
    required this.gesture,
    required this.action,
    required this.actionNameVi,
    this.target,
  });

  final String context;
  final String hand;
  final String gesture;
  final String action;
  final String actionNameVi;
  final String? target;
}

class ShortcutActionDefinition {
  const ShortcutActionDefinition({
    required this.code,
    required this.nameVi,
    required this.targetKind,
  });

  final String code;
  final String nameVi;
  final String targetKind;
}

/// Left-hand finger count shown for the selection gestures.
const fingerCountLabels = <String, String>{
  'POINTING': '1 ngón',
  'TWO_FINGERS': '2 ngón',
  'THREE_FINGERS': '3 ngón',
  'FOUR_FINGERS': '4 ngón',
  'OPEN_PALM': '5 ngón',
};

class GestureCatalog {
  const GestureCatalog({
    required this.gestures,
    required this.deviceTypes,
    required this.defaults,
    required this.defaultGestureKeys,
    required this.shortcutActions,
  });

  final List<GestureDefinition> gestures;
  final List<GestureDeviceType> deviceTypes;
  final List<DefaultGesture> defaults;

  /// "HAND:GESTURE" keys used by the defaults: they cannot be used in shortcuts.
  final Set<String> defaultGestureKeys;
  final List<ShortcutActionDefinition> shortcutActions;

  GestureDefinition? gesture(String code) {
    for (final g in gestures) {
      if (g.code == code) return g;
    }
    return null;
  }

  GestureDeviceType? deviceType(String code) {
    for (final t in deviceTypes) {
      if (t.code == code) return t;
    }
    return null;
  }

  String deviceTypeName(String code) => deviceType(code)?.nameVi ?? code;

  String gestureName(String code) => gesture(code)?.nameVi ?? code;

  /// "Tay trái 1 ngón" for the left-hand gesture that selects [type].
  String? selectLabel(String type) {
    final gesture = deviceType(type)?.selectGesture;
    if (gesture == null) return null;
    return 'Tay trái ${fingerCountLabels[gesture] ?? gestureName(gesture)}';
  }

  /// Default gestures that apply while [context] is selected (right hand) or always (GLOBAL).
  List<DefaultGesture> defaultsFor(String context) =>
      defaults.where((d) => d.context == context).toList();

  /// Human readable gesture of a shortcut key, e.g. "Dấu Rock · tay trái",
  /// "Nắm tay (trái) + Giơ ngón út (phải)".
  String describeGesture(String hand, String gesture) {
    if (hand == kHandCombo) {
      final parts = splitCombo(gesture);
      if (parts != null) {
        return '${gestureName(parts.$1)} (trái) + ${gestureName(parts.$2)} (phải)';
      }
    }
    return '${gestureName(gesture)} · ${handLabel(hand)}';
  }
}

String handLabel(String hand) => switch (hand) {
  kHandLeft => 'tay trái',
  kHandBoth => 'hai tay',
  kHandCombo => 'kết hợp hai tay',
  _ => 'tay phải',
};

class GestureShortcut {
  const GestureShortcut({
    required this.hand,
    required this.gesture,
    required this.action,
    required this.target,
    this.targetName,
  });

  final String hand;

  /// Gesture code; for a combo "LEFT+RIGHT".
  final String gesture;
  final String action;

  /// Device / scene / group id.
  final String target;

  /// Display name resolved by the backend (null when the target was deleted).
  final String? targetName;

  String get key => gestureKey(hand, gesture);

  bool sameTarget(String action, String target) =>
      this.action == action && this.target == target;

  @override
  bool operator ==(Object other) =>
      other is GestureShortcut &&
      other.hand == hand &&
      other.gesture == gesture &&
      other.action == action &&
      other.target == target;

  @override
  int get hashCode => Object.hash(hand, gesture, action, target);
}

class HomeGestureShortcuts {
  const HomeGestureShortcuts({
    required this.homeId,
    required this.canEdit,
    required this.shortcuts,
    this.updatedAt,
  });

  final String homeId;

  /// Only the home owner can edit; members get a read-only view.
  final bool canEdit;
  final List<GestureShortcut> shortcuts;
  final DateTime? updatedAt;
}

class GestureDeviceTarget {
  const GestureDeviceTarget({
    required this.id,
    required this.name,
    required this.gestureType,
    this.roomId,
    this.roomName,
    this.defaultDevice = false,
    this.gestureEnabled = true,
  });

  final String id;
  final String name;

  /// LIGHT / AC / FAN / WATER_PUMP / CURTAIN
  final String gestureType;
  final String? roomId;
  final String? roomName;

  /// Reachable with the default gestures (every enabled light; the first enabled device of the other types).
  final bool defaultDevice;

  /// false = the owner turned gesture control off for this device (see [GestureSettings]).
  final bool gestureEnabled;
}

/// Gesture AI settings of a home.
class GestureSettings {
  const GestureSettings({
    this.canEdit = false,
    this.idleTimeoutSeconds = defaultIdleTimeoutSeconds,
    this.disabledDeviceIds = const {},
    this.speakerAnnouncements = defaultSpeakerAnnouncements,
    this.requireActivation = defaultRequireActivation,
  });

  static const defaultIdleTimeoutSeconds = 60;
  static const defaultSpeakerAnnouncements = true;
  static const defaultRequireActivation = true;

  /// Choices offered in the app (0 = never turn off).
  static const idleTimeoutChoices = [15, 30, 60, 120, 300, 600, 0];

  final bool canEdit;

  /// After this many seconds without any recognized gesture, gesture control goes back to
  /// "not activated" (both hands SHAKA to start again). 0 = never.
  final int idleTimeoutSeconds;

  /// Devices excluded from gesture control.
  final Set<String> disabledDeviceIds;

  /// The gesture camera reads its results aloud on the home speaker ("Đã bật Đèn trần"...).
  /// Gestures only: the voice assistant is not affected.
  final bool speakerAnnouncements;

  /// true = gesture control starts only after both hands show SHAKA (and [idleTimeoutSeconds] turns it
  /// off again). false = the camera controls the devices as soon as it sees a gesture.
  final bool requireActivation;
}

/// "30 giây", "2 phút", "Không tự tắt".
String idleTimeoutLabel(int seconds) {
  if (seconds <= 0) return 'Không tự tắt';
  if (seconds < 60) return '$seconds giây';
  if (seconds % 60 == 0) return '${seconds ~/ 60} phút';
  return '${seconds ~/ 60} phút ${seconds % 60} giây';
}

class GestureNamedTarget {
  const GestureNamedTarget({required this.id, required this.name});

  final String id;
  final String name;
}

/// What shortcuts can point at in a home.
class GestureTargets {
  const GestureTargets({
    this.devices = const [],
    this.scenes = const [],
    this.groups = const [],
  });

  final List<GestureDeviceTarget> devices;
  final List<GestureNamedTarget> scenes;
  final List<GestureNamedTarget> groups;

  String? nameOf(String kind, String id) {
    final Iterable<GestureNamedTarget> list = switch (kind) {
      GestureTargetKind.device => devices.map(
        (d) => GestureNamedTarget(id: d.id, name: d.name),
      ),
      GestureTargetKind.scene => scenes,
      GestureTargetKind.group => groups,
      _ => const <GestureNamedTarget>[],
    };
    for (final t in list) {
      if (t.id == id) return t.name;
    }
    return null;
  }
}

/// Labels of the gesture groups in the picker.
const gestureCategoryLabels = <String, String>{
  'STATIC_ONE_HAND': 'Tĩnh – một tay',
  'DYNAMIC_ONE_HAND': 'Động – một tay',
  'STATIC_TWO_HAND': 'Tĩnh – hai tay',
  'DYNAMIC_TWO_HAND': 'Động – hai tay',
  'BODY_POSE': 'Tư thế cơ thể',
};
