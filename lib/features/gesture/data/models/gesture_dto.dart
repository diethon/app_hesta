import '../../domain/gesture_models.dart';

/// Parsers for `/api/v1/gestures/catalog`, `/api/v1/homes/{homeId}/gesture-shortcuts`,
/// `/api/v1/homes/{homeId}/gesture-targets` and `/api/v1/homes/{homeId}/gesture-settings`.
class GestureDto {
  const GestureDto._();

  static List<Map<String, dynamic>> _list(
    Map<String, dynamic> json,
    String key,
  ) => (json[key] as List? ?? const [])
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();

  static GestureCatalog catalogFromJson(Map<String, dynamic> json) {
    return GestureCatalog(
      gestures: _list(json, 'gestures')
          .map(
            (g) => GestureDefinition(
              code: g['code'].toString(),
              nameVi: (g['nameVi'] ?? g['code']).toString(),
              descriptionVi: (g['descriptionVi'] ?? '').toString(),
              category: (g['category'] ?? 'STATIC_ONE_HAND').toString(),
              sources: _strings(g['sources']),
              reserved: g['reserved'] == true,
              reservedReason: g['reservedReason'] as String?,
              hands: g['hands'] == null
                  ? const [kHandRight]
                  : _strings(g['hands']),
            ),
          )
          .toList(),
      deviceTypes: _list(json, 'deviceTypes')
          .map(
            (t) => GestureDeviceType(
              code: t['code'].toString(),
              nameVi: (t['nameVi'] ?? t['code']).toString(),
              selectGesture: t['selectGesture']?.toString(),
            ),
          )
          .toList(),
      defaults: _list(json, 'defaults')
          .map(
            (d) => DefaultGesture(
              context: (d['context'] ?? 'GLOBAL').toString(),
              hand: (d['hand'] ?? kHandRight).toString(),
              gesture: d['gesture'].toString(),
              action: d['action'].toString(),
              actionNameVi: (d['actionNameVi'] ?? d['action']).toString(),
              target: d['target']?.toString(),
            ),
          )
          .toList(),
      defaultGestureKeys: _strings(json['defaultGestureKeys']).toSet(),
      shortcutActions: _list(json, 'shortcutActions')
          .map(
            (a) => ShortcutActionDefinition(
              code: a['code'].toString(),
              nameVi: (a['nameVi'] ?? a['code']).toString(),
              targetKind: (a['targetKind'] ?? '').toString(),
            ),
          )
          .toList(),
    );
  }

  static HomeGestureShortcuts shortcutsFromJson(Map<String, dynamic> json) {
    final updatedAt = json['updatedAt'];
    return HomeGestureShortcuts(
      homeId: (json['homeId'] ?? '').toString(),
      canEdit: json['canEdit'] == true,
      shortcuts: _list(json, 'shortcuts')
          .where(
            (s) =>
                s['gesture'] != null &&
                s['action'] != null &&
                s['target'] != null,
          )
          .map(
            (s) => GestureShortcut(
              hand: (s['hand'] ?? kHandRight).toString(),
              gesture: s['gesture'].toString(),
              action: s['action'].toString(),
              target: s['target'].toString(),
              targetName: s['targetName']?.toString(),
            ),
          )
          .toList(),
      updatedAt: updatedAt is String ? DateTime.tryParse(updatedAt) : null,
    );
  }

  static GestureTargets targetsFromJson(Map<String, dynamic> json) {
    List<GestureNamedTarget> named(String key) => _list(json, key)
        .map(
          (t) => GestureNamedTarget(
            id: t['id'].toString(),
            name: (t['name'] ?? '').toString(),
          ),
        )
        .toList();

    return GestureTargets(
      devices: _list(json, 'devices')
          .where((d) => d['gestureType'] != null)
          .map(
            (d) => GestureDeviceTarget(
              id: d['id'].toString(),
              name: (d['name'] ?? '').toString(),
              gestureType: d['gestureType'].toString(),
              roomId: d['roomId']?.toString(),
              roomName: d['roomName']?.toString(),
              defaultDevice: d['defaultDevice'] == true,
              // Older backend without the flag: every device is enabled.
              gestureEnabled: d['gestureEnabled'] != false,
            ),
          )
          .toList(),
      scenes: named('scenes'),
      groups: named('groups'),
    );
  }

  static Map<String, dynamic> saveRequest(List<GestureShortcut> shortcuts) => {
    'shortcuts': [
      for (final s in shortcuts)
        {
          'gesture': s.gesture,
          'hand': s.hand,
          'action': s.action,
          'target': s.target,
        },
    ],
  };

  static GestureSettings settingsFromJson(Map<String, dynamic> json) {
    final timeout = json['idleTimeoutSeconds'];
    return GestureSettings(
      canEdit: json['canEdit'] == true,
      idleTimeoutSeconds: timeout is num
          ? timeout.toInt()
          : GestureSettings.defaultIdleTimeoutSeconds,
      disabledDeviceIds: _strings(json['disabledDeviceIds']).toSet(),
      speakerAnnouncements: json['speakerAnnouncements'] is bool
          ? json['speakerAnnouncements'] as bool
          : GestureSettings.defaultSpeakerAnnouncements,
      requireActivation: json['requireActivation'] is bool
          ? json['requireActivation'] as bool
          : GestureSettings.defaultRequireActivation,
    );
  }

  static Map<String, dynamic> settingsRequest({
    int? idleTimeoutSeconds,
    Set<String>? disabledDeviceIds,
    bool? speakerAnnouncements,
    bool? requireActivation,
  }) => {
    if (idleTimeoutSeconds != null) 'idleTimeoutSeconds': idleTimeoutSeconds,
    if (disabledDeviceIds != null)
      'disabledDeviceIds': disabledDeviceIds.toList(),
    if (speakerAnnouncements != null)
      'speakerAnnouncements': speakerAnnouncements,
    if (requireActivation != null) 'requireActivation': requireActivation,
  };

  static List<String> _strings(Object? raw) =>
      (raw as List? ?? const []).map((e) => e.toString()).toList();
}
