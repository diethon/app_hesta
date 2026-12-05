import '../../../core/exceptions/app_exception.dart';
import '../domain/gesture_models.dart';
import '../domain/gesture_repository.dart';

/// Offline repository for USE_MOCK builds; mirrors the backend catalog, defaults and validation.
class MockGestureRepository implements GestureRepository {
  MockGestureRepository({this.canEdit = true});

  final bool canEdit;
  List<GestureShortcut> _shortcuts = const [];
  int _idleTimeoutSeconds = GestureSettings.defaultIdleTimeoutSeconds;
  bool _speakerAnnouncements = GestureSettings.defaultSpeakerAnnouncements;
  bool _requireActivation = GestureSettings.defaultRequireActivation;
  Set<String> _disabled = const {};

  /// Types the left hand selects with 1-5 fingers (they have a default device).
  static const _selectableTypes = {'LIGHT', 'AC', 'FAN', 'CURTAIN', 'TV'};

  /// [targets] with [disabled] devices excluded from gesture control and the default devices recomputed
  /// like the backend: every enabled light, the first enabled device of the other selectable types.
  static GestureTargets targetsWith(Set<String> disabled) {
    final typesWithDefault = <String>{};
    return GestureTargets(
      devices: [
        for (final d in targets.devices)
          GestureDeviceTarget(
            id: d.id,
            name: d.name,
            gestureType: d.gestureType,
            roomId: d.roomId,
            roomName: d.roomName,
            gestureEnabled: !disabled.contains(d.id),
            defaultDevice:
                !disabled.contains(d.id) &&
                _selectableTypes.contains(d.gestureType) &&
                (d.gestureType == 'LIGHT' ||
                    typesWithDefault.add(d.gestureType)),
          ),
      ],
      scenes: targets.scenes,
      groups: targets.groups,
    );
  }

  GestureTargets get _targets => targetsWith(_disabled);

  static const _s1 = 'STATIC_ONE_HAND';
  static const _d1 = 'DYNAMIC_ONE_HAND';
  static const _s2 = 'STATIC_TWO_HAND';
  static const _d2 = 'DYNAMIC_TWO_HAND';

  static GestureDefinition _g(
    String code,
    String name,
    String desc, [
    String category = _s1,
    String? reservedReason,
  ]) => GestureDefinition(
    code: code,
    nameVi: name,
    descriptionVi: desc,
    category: category,
    reserved: reservedReason != null,
    reservedReason: reservedReason,
    hands: switch (category) {
      _s1 => const [kHandRight, kHandLeft],
      _d1 => const [kHandRight],
      _ => const [kHandBoth],
    },
  );

  static final _gestures = [
    _g('OPEN_PALM', 'Xòe bàn tay', 'Năm ngón duỗi, lòng bàn tay hướng camera.'),
    _g('FIST', 'Nắm tay', 'Các ngón khép thành nắm đấm.'),
    _g(
      'THUMBS_UP',
      'Ngón cái hướng lên',
      'Ngón cái chỉ lên, các ngón khác khép.',
    ),
    _g(
      'THUMBS_DOWN',
      'Ngón cái hướng xuống',
      'Ngón cái chỉ xuống, các ngón khác khép.',
    ),
    _g(
      'THUMB_LEFT',
      'Ngón cái chỉ trái',
      'Ngón cái chỉ ngang sang trái màn hình, các ngón khác khép.',
    ),
    _g(
      'THUMB_RIGHT',
      'Ngón cái chỉ phải',
      'Ngón cái chỉ ngang sang phải màn hình, các ngón khác khép.',
    ),
    _g('POINTING', 'Chỉ ngón trỏ', 'Chỉ ngón trỏ duỗi (1 ngón).'),
    _g('TWO_FINGERS', 'Hai ngón / chữ V', 'Ngón trỏ và ngón giữa duỗi.'),
    _g('THREE_FINGERS', 'Ba ngón', 'Ngón trỏ, giữa, áp út duỗi.'),
    _g('FOUR_FINGERS', 'Bốn ngón', 'Bốn ngón duỗi, ngón cái khép.'),
    _g('PINKY_UP', 'Giơ ngón út', 'Chỉ ngón út duỗi.'),
    _g('SHAKA', 'Dấu Shaka / gọi điện', 'Ngón cái và ngón út duỗi.'),
    _g('ROCK', 'Dấu Rock', 'Ngón trỏ và ngón út duỗi, ngón cái khép.'),
    _g('ILOVEYOU', 'Dấu I Love You', 'Ngón cái, ngón trỏ và ngón út duỗi.'),
    _g(
      'FINGER_GUN',
      'Hình chữ L / súng',
      'Ngón cái và ngón trỏ duỗi tạo góc vuông.',
    ),
    _g(
      'PINCH',
      'Chụm ngón',
      'Đầu ngón cái và ngón trỏ chạm nhau, các ngón khác khép.',
    ),
    _g(
      'OK_SIGN',
      'Dấu OK',
      'Ngón cái và ngón trỏ tạo vòng tròn.',
      _s1,
      'Dùng để xác nhận / thoát chế độ chỉnh độ sáng, màu, hẹn giờ, âm lượng TV và là nút OK của TV.',
    ),
    _g(
      'HAND_HEART',
      'Tạo hình trái tim',
      'Hai tay chạm đầu ngón cái và ngón trỏ tạo hình trái tim.',
      _s2,
    ),
    _g(
      'SWIPE_LEFT',
      'Vuốt sang trái',
      'Vuốt nhanh tay phải từ phải sang trái.',
      _d1,
    ),
    _g(
      'SWIPE_RIGHT',
      'Vuốt sang phải',
      'Vuốt nhanh tay phải từ trái sang phải.',
      _d1,
    ),
    _g('MOVE_UP', 'Vuốt lên', 'Di chuyển tay nhanh lên trên.', _d1),
    _g('MOVE_DOWN', 'Vuốt xuống', 'Di chuyển tay nhanh xuống dưới.', _d1),
    _g('PUSH_FORWARD', 'Đẩy tay tới', 'Đẩy bàn tay về phía camera.', _d1),
    _g('PULL_BACK', 'Kéo tay lui', 'Kéo bàn tay ra xa camera.', _d1),
    _g('WAVE', 'Vẫy tay', 'Vẫy tay qua lại 1-2 lần.', _d1),
    _g(
      'DOUBLE_WAVE',
      'Vẫy tay nhiều lần',
      'Vẫy tay qua lại từ 2 lượt trở lên.',
      _d1,
    ),
    _g(
      'CIRCLE_CW',
      'Vẽ vòng tròn thuận chiều',
      'Đầu ngón trỏ vẽ vòng tròn theo chiều kim đồng hồ.',
      _d1,
    ),
    _g(
      'CIRCLE_CCW',
      'Vẽ vòng tròn ngược chiều',
      'Đầu ngón trỏ vẽ vòng tròn ngược chiều kim đồng hồ.',
      _d1,
    ),
    _g(
      'HANDS_APART',
      'Kéo hai tay ra xa',
      'Hai tay cùng lúc di chuyển ra xa nhau (zoom in).',
      _d2,
    ),
    _g(
      'HANDS_TOGETHER',
      'Kéo hai tay lại gần',
      'Hai tay cùng lúc di chuyển lại gần nhau (zoom out).',
      _d2,
    ),
  ];

  static const _actionNames = {
    'SELECT_TYPE': 'Chọn loại thiết bị',
    'DEVICE_NEXT': 'Thiết bị cùng loại tiếp theo',
    'DEVICE_PREV': 'Thiết bị cùng loại trước đó',
    'POWER_ON': 'Bật',
    'POWER_OFF': 'Tắt',
    'BRIGHTNESS_MODE': 'Vào chế độ chỉnh độ sáng',
    'COLOR_MODE': 'Vào chế độ chỉnh màu RGB',
    'TEMP_UP': 'Tăng nhiệt độ 1°C',
    'TEMP_DOWN': 'Giảm nhiệt độ 1°C',
    'MODE_NEXT': 'Chế độ tiếp theo (AUTO→COOL→DRY→HEAT)',
    'MODE_PREV': 'Chế độ trước đó',
    'SWING_TOGGLE': 'Bật/tắt swing',
    'FAN_SPEED_NEXT': 'Tốc độ quạt AC tiếp theo',
    'FAN_SPEED_PREV': 'Tốc độ quạt AC trước đó',
    'TIMER_SETUP': 'Vào chế độ hẹn giờ tắt',
    'OPEN': 'Mở',
    'CLOSE': 'Đóng',
    'STOP': 'Dừng',
    'TV_NAV_MODE': 'Vào chế độ phím điều hướng TV (lên/xuống/trái/phải/OK)',
    'TV_VOLUME_MODE': 'Vào chế độ chỉnh âm lượng TV',
  };

  static List<DefaultGesture> _right(
    String context,
    Map<String, String> table,
  ) => [
    for (final e in table.entries)
      DefaultGesture(
        context: context,
        hand: kHandRight,
        gesture: e.key,
        action: e.value,
        actionNameVi: _actionNames[e.value] ?? e.value,
      ),
  ];

  static const _power = {
    'OPEN_PALM': 'POWER_ON',
    'FOUR_FINGERS': 'POWER_ON',
    'FIST': 'POWER_OFF',
    'THUMBS_UP': 'POWER_OFF',
    'PINCH': 'POWER_OFF',
  };

  static final _defaults = <DefaultGesture>[
    for (final e in const {
      'POINTING': 'LIGHT',
      'TWO_FINGERS': 'AC',
      'THREE_FINGERS': 'FAN',
      'FOUR_FINGERS': 'CURTAIN',
      'OPEN_PALM': 'TV',
    }.entries)
      DefaultGesture(
        context: 'GLOBAL',
        hand: kHandLeft,
        gesture: e.key,
        action: 'SELECT_TYPE',
        actionNameVi: 'Chọn loại thiết bị',
        target: e.value,
      ),
    ..._right('LIGHT', {
      ..._power,
      'TWO_FINGERS': 'BRIGHTNESS_MODE',
      'POINTING': 'COLOR_MODE',
      'FINGER_GUN': 'DEVICE_NEXT',
    }),
    ..._right('AC', {
      ..._power,
      'POINTING': 'TEMP_UP',
      'TWO_FINGERS': 'TEMP_DOWN',
      'CIRCLE_CW': 'MODE_NEXT',
      'CIRCLE_CCW': 'MODE_PREV',
      'SHAKA': 'SWING_TOGGLE',
      'SWIPE_RIGHT': 'FAN_SPEED_NEXT',
      'SWIPE_LEFT': 'FAN_SPEED_PREV',
      'THREE_FINGERS': 'TIMER_SETUP',
    }),
    ..._right('FAN', _power),
    ..._right('ROLLING_DOOR', _openable),
    ..._right('TV', {
      ..._power,
      'POINTING': 'TV_NAV_MODE',
      'TWO_FINGERS': 'TV_VOLUME_MODE',
    }),
    ..._right('CURTAIN', _openable),
    ..._right('WATER_PUMP', _power),
  ];

  static const _openable = {
    'OPEN_PALM': 'OPEN',
    'FOUR_FINGERS': 'OPEN',
    'FIST': 'CLOSE',
    'THUMBS_UP': 'CLOSE',
    'PINCH': 'CLOSE',
    'POINTING': 'STOP',
  };

  static final catalog = GestureCatalog(
    gestures: _gestures,
    deviceTypes: const [
      GestureDeviceType(
        code: 'LIGHT',
        nameVi: 'Đèn',
        selectGesture: 'POINTING',
      ),
      GestureDeviceType(
        code: 'AC',
        nameVi: 'Điều hòa',
        selectGesture: 'TWO_FINGERS',
      ),
      GestureDeviceType(
        code: 'FAN',
        nameVi: 'Quạt',
        selectGesture: 'THREE_FINGERS',
      ),
      GestureDeviceType(
        code: 'CURTAIN',
        nameVi: 'Rèm',
        selectGesture: 'FOUR_FINGERS',
      ),
      GestureDeviceType(code: 'TV', nameVi: 'TV', selectGesture: 'OPEN_PALM'),
      // No finger: selected with a shortcut
      GestureDeviceType(code: 'ROLLING_DOOR', nameVi: 'Cửa cuốn'),
      GestureDeviceType(code: 'WATER_PUMP', nameVi: 'Máy bơm nước'),
    ],
    defaults: _defaults,
    defaultGestureKeys: {
      for (final d in _defaults) gestureKey(d.hand, d.gesture),
      gestureKey(kHandRight, 'MOVE_UP'),
      gestureKey(kHandRight, 'MOVE_DOWN'),
      // Left half of the start gesture (SHAKA on both hands)
      gestureKey(kHandLeft, 'SHAKA'),
    },
    shortcutActions: const [
      ShortcutActionDefinition(
        code: 'SELECT_DEVICE',
        nameVi: 'Chọn thiết bị cụ thể',
        targetKind: GestureTargetKind.device,
      ),
      ShortcutActionDefinition(
        code: 'RUN_SCENE',
        nameVi: 'Chạy kịch bản',
        targetKind: GestureTargetKind.scene,
      ),
      ShortcutActionDefinition(
        code: 'GROUP_ON',
        nameVi: 'Bật nhóm thiết bị',
        targetKind: GestureTargetKind.group,
      ),
      ShortcutActionDefinition(
        code: 'GROUP_OFF',
        nameVi: 'Tắt nhóm thiết bị',
        targetKind: GestureTargetKind.group,
      ),
    ],
  );

  static const targets = GestureTargets(
    devices: [
      GestureDeviceTarget(
        id: 'dev-light-ceiling',
        name: 'Đèn trần phòng khách',
        gestureType: 'LIGHT',
        roomName: 'Phòng khách',
        defaultDevice: true,
      ),
      GestureDeviceTarget(
        id: 'dev-light-bed',
        name: 'Đèn ngủ',
        gestureType: 'LIGHT',
        roomName: 'Phòng ngủ',
        defaultDevice: true,
      ),
      GestureDeviceTarget(
        id: 'dev-ac-bed',
        name: 'Điều hòa phòng ngủ',
        gestureType: 'AC',
        roomName: 'Phòng ngủ',
        defaultDevice: true,
      ),
      GestureDeviceTarget(
        id: 'dev-fan-living',
        name: 'Quạt phòng khách',
        gestureType: 'FAN',
        roomName: 'Phòng khách',
        defaultDevice: true,
      ),
      GestureDeviceTarget(
        id: 'dev-fan-bed',
        name: 'Quạt phòng ngủ',
        gestureType: 'FAN',
        roomName: 'Phòng ngủ',
      ),
      GestureDeviceTarget(
        id: 'dev-rolling-door',
        name: 'Cửa cuốn gara',
        gestureType: 'ROLLING_DOOR',
        roomName: 'Gara',
      ),
      GestureDeviceTarget(
        id: 'dev-tv-living',
        name: 'TV phòng khách',
        gestureType: 'TV',
        roomName: 'Phòng khách',
        defaultDevice: true,
      ),
      GestureDeviceTarget(
        id: 'dev-curtain-living',
        name: 'Rèm phòng khách',
        gestureType: 'CURTAIN',
        roomName: 'Phòng khách',
        defaultDevice: true,
      ),
      GestureDeviceTarget(
        id: 'dev-curtain-bed',
        name: 'Rèm phòng ngủ',
        gestureType: 'CURTAIN',
        roomName: 'Phòng ngủ',
      ),
      GestureDeviceTarget(
        id: 'dev-pump',
        name: 'Máy bơm sân vườn',
        gestureType: 'WATER_PUMP',
        roomName: 'Sân vườn',
      ),
    ],
    scenes: [
      GestureNamedTarget(id: 'scene-movie', name: 'Xem phim'),
      GestureNamedTarget(id: 'scene-sleep', name: 'Đi ngủ'),
    ],
    groups: [GestureNamedTarget(id: 'group-floor1', name: 'Đèn tầng 1')],
  );

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 150));

  HomeGestureShortcuts _home(String homeId) => HomeGestureShortcuts(
    homeId: homeId,
    canEdit: canEdit,
    shortcuts: [
      for (final s in _shortcuts)
        GestureShortcut(
          hand: s.hand,
          gesture: s.gesture,
          action: s.action,
          target: s.target,
          targetName: targets.nameOf(_kindOf(s.action), s.target),
        ),
    ],
  );

  @override
  Future<GestureCatalog> getCatalog() async {
    await _delay();
    return catalog;
  }

  @override
  Future<HomeGestureShortcuts> getShortcuts(String homeId) async {
    await _delay();
    return _home(homeId);
  }

  @override
  Future<GestureTargets> getTargets(String homeId) async {
    await _delay();
    return _targets;
  }

  @override
  Future<HomeGestureShortcuts> saveShortcuts({
    required String homeId,
    required List<GestureShortcut> shortcuts,
  }) async {
    await _delay();
    if (!canEdit) {
      throw const ValidationException('Chỉ chủ nhà mới được thay đổi cử chỉ.');
    }
    _shortcuts = validate(shortcuts, _targets);
    return _home(homeId);
  }

  @override
  Future<HomeGestureShortcuts> resetShortcuts(String homeId) async {
    await _delay();
    if (!canEdit) {
      throw const ValidationException('Chỉ chủ nhà mới được thay đổi cử chỉ.');
    }
    _shortcuts = const [];
    return _home(homeId);
  }

  GestureSettings _settings() => GestureSettings(
    canEdit: canEdit,
    idleTimeoutSeconds: _idleTimeoutSeconds,
    disabledDeviceIds: _disabled,
    speakerAnnouncements: _speakerAnnouncements,
    requireActivation: _requireActivation,
  );

  @override
  Future<GestureSettings> getSettings(String homeId) async {
    await _delay();
    return _settings();
  }

  @override
  Future<GestureSettings> saveSettings({
    required String homeId,
    int? idleTimeoutSeconds,
    Set<String>? disabledDeviceIds,
    bool? speakerAnnouncements,
    bool? requireActivation,
  }) async {
    await _delay();
    if (!canEdit) {
      throw const ValidationException('Chỉ chủ nhà mới được thay đổi cử chỉ.');
    }
    if (idleTimeoutSeconds != null &&
        (idleTimeoutSeconds < 0 || idleTimeoutSeconds > 3600)) {
      throw const ValidationException(
        'Thời gian tự tắt phải từ 0 đến 3600 giây',
      );
    }
    if (disabledDeviceIds != null) {
      for (final type in {for (final d in targets.devices) d.gestureType}) {
        final ofType = targets.devices.where((d) => d.gestureType == type);
        if (ofType.every((d) => disabledDeviceIds.contains(d.id))) {
          throw const ValidationException(
            'Phải giữ ít nhất một thiết bị mỗi loại được điều khiển bằng cử chỉ',
          );
        }
      }
      _disabled = Set.unmodifiable(disabledDeviceIds);
      // Like the backend: drop shortcuts of devices that are disabled or became a default device.
      final now = _targets;
      _shortcuts = [
        for (final s in _shortcuts)
          if (s.action != GestureShortcutAction.selectDevice ||
              now.devices.any(
                (d) => d.id == s.target && d.gestureEnabled && !d.defaultDevice,
              ))
            s,
      ];
    }
    _idleTimeoutSeconds = idleTimeoutSeconds ?? _idleTimeoutSeconds;
    _speakerAnnouncements = speakerAnnouncements ?? _speakerAnnouncements;
    _requireActivation = requireActivation ?? _requireActivation;
    return _settings();
  }

  static String _kindOf(String action) => switch (action) {
    GestureShortcutAction.selectDevice => GestureTargetKind.device,
    GestureShortcutAction.runScene => GestureTargetKind.scene,
    _ => GestureTargetKind.group,
  };

  /// Same rules as backend GestureShortcutServiceImpl.validate.
  static List<GestureShortcut> validate(
    List<GestureShortcut> shortcuts, [
    GestureTargets targets = MockGestureRepository.targets,
  ]) {
    final byKey = <String, GestureShortcut>{};
    final byTarget = <String, String>{};

    GestureDefinition check(String hand, String code) {
      final g = catalog.gesture(code);
      if (g == null) {
        throw ValidationException('Cử chỉ không tồn tại trong danh mục: $code');
      }
      if (g.reserved) {
        throw ValidationException(
          'Cử chỉ ${g.nameVi} là cử chỉ hệ thống, không thể gán',
        );
      }
      if (!g.hands.contains(hand)) {
        throw ValidationException(
          'Cử chỉ ${g.nameVi} không thực hiện được bằng ${handLabel(hand)}',
        );
      }
      if (catalog.defaultGestureKeys.contains(gestureKey(hand, code))) {
        throw ValidationException(
          'Cử chỉ ${g.nameVi} (${handLabel(hand)}) đang dùng cho điều khiển mặc định',
        );
      }
      return g;
    }

    for (final s in shortcuts) {
      if (s.hand == kHandCombo) {
        final parts = splitCombo(s.gesture);
        if (parts == null) {
          throw ValidationException(
            'Cử chỉ kết hợp phải có dạng TRÁI+PHẢI: ${s.gesture}',
          );
        }
        if (!check(kHandLeft, parts.$1).isStaticOneHand ||
            !check(kHandRight, parts.$2).isStaticOneHand) {
          throw const ValidationException(
            'Cử chỉ kết hợp chỉ dùng cử chỉ tĩnh một tay',
          );
        }
      } else {
        check(s.hand, s.gesture);
      }
      final kind = _kindOf(s.action);
      if (catalog.shortcutActions.every((a) => a.code != s.action)) {
        throw ValidationException(
          'Hành động không dùng được cho phím tắt: ${s.action}',
        );
      }
      final name = targets.nameOf(kind, s.target);
      if (name == null) {
        throw ValidationException(
          'Đối tượng không tồn tại trong nhà này: ${s.target}',
        );
      }
      if (kind == GestureTargetKind.device &&
          targets.devices.any((d) => d.id == s.target && !d.gestureEnabled)) {
        throw ValidationException('$name đang tắt điều khiển bằng cử chỉ');
      }
      if (kind == GestureTargetKind.device &&
          targets.devices.any((d) => d.id == s.target && d.defaultDevice)) {
        throw ValidationException('$name đã có cử chỉ mặc định');
      }
      final existing = byKey[s.key];
      if (existing != null && existing != s) {
        throw ValidationException(
          'Cử chỉ ${catalog.describeGesture(s.hand, s.gesture)} đã được gán cho một phím tắt khác',
        );
      }
      final previous = byTarget.putIfAbsent(
        '${s.action}|${s.target}',
        () => s.key,
      );
      if (previous != s.key) {
        throw ValidationException('$name đã có cử chỉ');
      }
      byKey[s.key] = s;
    }

    for (final s in byKey.values) {
      if (s.hand != kHandCombo) continue;
      final parts = splitCombo(s.gesture)!;
      if (byKey.containsKey(gestureKey(kHandLeft, parts.$1)) ||
          byKey.containsKey(gestureKey(kHandRight, parts.$2))) {
        throw ValidationException(
          'Một phần của cử chỉ kết hợp ${catalog.describeGesture(s.hand, s.gesture)} đã là phím tắt riêng',
        );
      }
    }
    return byKey.values.toList();
  }
}
