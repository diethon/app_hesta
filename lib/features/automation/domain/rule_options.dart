// Danh mục lựa chọn của trình soạn quy tắc, chép từ bản web
// (frontend_hesta/src/components/deviceActionOptions.ts, ConditionCard.tsx,
// EventPickerSheet.tsx, TemplateGrid.tsx) để app và web tạo ra cùng một quy tắc.
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons_500.dart';

import '../../devices/domain/device.dart';
import 'automation_models.dart' show RuleAction, RuleCondition;

enum ActionValueKind { none, percentage, number, text, color, json }

class ActionOption {
  const ActionOption(this.code, this.label, this.kind, {this.parameterKey});

  final String code;
  final String label;
  final ActionValueKind kind;
  final String? parameterKey;
}

const actionOptions = <ActionOption>[
  ActionOption('TURN_ON', 'Bật nguồn', ActionValueKind.none),
  ActionOption('TURN_OFF', 'Tắt nguồn', ActionValueKind.none),
  ActionOption('TOGGLE', 'Đổi bật ⇄ tắt', ActionValueKind.none),
  ActionOption(
    'SET_BRIGHTNESS',
    'Đặt độ sáng',
    ActionValueKind.percentage,
    parameterKey: 'level',
  ),
  ActionOption(
    'SET_RGB',
    'Đặt màu RGB',
    ActionValueKind.color,
    parameterKey: 'color',
  ),
  ActionOption(
    'SET_COLOR',
    'Đổi màu',
    ActionValueKind.color,
    parameterKey: 'color',
  ),
  ActionOption(
    'SET_TEMPERATURE',
    'Đặt nhiệt độ',
    ActionValueKind.number,
    parameterKey: 'temperature',
  ),
  ActionOption(
    'SET_SPEED',
    'Đặt tốc độ',
    ActionValueKind.percentage,
    parameterKey: 'speed',
  ),
  ActionOption(
    'SET_MODE',
    'Đặt chế độ',
    ActionValueKind.text,
    parameterKey: 'mode',
  ),
  ActionOption('OPEN', 'Mở cửa', ActionValueKind.none),
  ActionOption('CLOSE', 'Đóng cửa', ActionValueKind.none),
  ActionOption('STOP', 'Dừng cửa', ActionValueKind.none),
  ActionOption('SET_STATE', 'Đặt trạng thái nâng cao', ActionValueKind.json),
  // Lệnh riêng của firmware (giống web): quạt gió máy lạnh, góc cửa, phím TV, đèn garage tự sáng.
  ActionOption(
    'SET_FAN',
    'Đặt tốc độ quạt',
    ActionValueKind.text,
    parameterKey: 'fan',
  ),
  ActionOption(
    'SET_ANGLE',
    'Đặt góc mở',
    ActionValueKind.number,
    parameterKey: 'angle',
  ),
  ActionOption('VOL_UP', 'Tăng âm lượng', ActionValueKind.none),
  ActionOption('VOL_DOWN', 'Giảm âm lượng', ActionValueKind.none),
  ActionOption('MUTE', 'Tắt / mở tiếng', ActionValueKind.none),
  ActionOption('CH_UP', 'Kênh tiếp theo', ActionValueKind.none),
  ActionOption('CH_DOWN', 'Kênh trước', ActionValueKind.none),
  ActionOption(
    'ENABLE_AUTO_LIGHT',
    'Bật tự sáng khi có người',
    ActionValueKind.none,
  ),
  ActionOption(
    'DISABLE_AUTO_LIGHT',
    'Tắt tự sáng khi có người',
    ActionValueKind.none,
  ),
];

const _actionsByType = <String, List<String>>{
  'LIGHT': ['TURN_ON', 'TURN_OFF', 'TOGGLE', 'SET_BRIGHTNESS'],
  'LED': ['TURN_ON', 'TURN_OFF', 'TOGGLE', 'SET_BRIGHTNESS'],
  'LED_RGB': [
    'TURN_ON',
    'TURN_OFF',
    'TOGGLE',
    'SET_BRIGHTNESS',
    'SET_RGB',
    'SET_COLOR',
  ],
  'FAN': ['TURN_ON', 'TURN_OFF', 'TOGGLE', 'SET_SPEED'],
  'AC': [
    'TURN_ON',
    'TURN_OFF',
    'TOGGLE',
    'SET_TEMPERATURE',
    'SET_MODE',
    'SET_FAN',
  ],
  'AIR_CONDITIONER': [
    'TURN_ON',
    'TURN_OFF',
    'TOGGLE',
    'SET_TEMPERATURE',
    'SET_MODE',
    'SET_FAN',
  ],
  'SOCKET': ['TURN_ON', 'TURN_OFF', 'TOGGLE'],
  'SMART_PLUG': ['TURN_ON', 'TURN_OFF', 'TOGGLE'],
  'WATER_PUMP': ['TURN_ON', 'TURN_OFF', 'TOGGLE'],
  // Firmware báo loại máy bơm là PUMP.
  'PUMP': ['TURN_ON', 'TURN_OFF', 'TOGGLE'],
  'TV': [
    'TURN_ON',
    'TURN_OFF',
    'TOGGLE',
    'VOL_UP',
    'VOL_DOWN',
    'MUTE',
    'CH_UP',
    'CH_DOWN',
  ],
  // Máy tính chỉ tắt được từ xa (vd. tự động tắt lúc 21:30).
  'COMPUTER': ['TURN_OFF'],
  'DOOR': ['OPEN', 'CLOSE', 'STOP', 'SET_ANGLE'],
  'GATE': ['OPEN', 'CLOSE', 'STOP'],
  'ROLLING_DOOR': ['OPEN', 'CLOSE', 'STOP'],
  'CURTAIN': ['OPEN', 'CLOSE', 'STOP', 'TURN_ON', 'TURN_OFF', 'TOGGLE'],
};

/// Mã loại thiết bị kiểu backend (LIGHT, AC, GATE…) suy từ rawType hoặc enum của app.
String deviceTypeCode(Device d) {
  final raw = (d.rawType ?? '').toUpperCase();
  if (raw.isNotEmpty) {
    if (raw == 'RGB_LED' || raw == 'RGB' || raw == 'LED_STRIP') {
      return 'LED_RGB';
    }
    if (raw == 'THERMOSTAT') return 'AC';
    return raw;
  }
  return switch (d.type) {
    DeviceType.light => 'LIGHT',
    DeviceType.ledRgb => 'LED_RGB',
    DeviceType.thermostat => 'AC',
    DeviceType.fan => 'FAN',
    DeviceType.speaker => 'SOCKET',
    DeviceType.lock => 'GATE',
    DeviceType.sensor => 'SENSOR',
    DeviceType.camera => 'CAMERA',
    DeviceType.waterPump => 'WATER_PUMP',
    DeviceType.tv => 'TV',
    DeviceType.computer => 'COMPUTER',
  };
}

/// Lệnh hợp lệ cho thiết bị. "SET_STATE" (gõ JSON) là lệnh kỹ thuật nên không đưa ra cho người dùng.
/// Giống getDeviceActions của web: ưu tiên capabilities backend gửi, không có thì suy theo loại thiết bị.
List<ActionOption> deviceActions(Device d) {
  final caps = d.capabilities ?? const <String, List<String>>{};
  final allowed = <String>{};
  if (caps.isEmpty) {
    allowed.addAll(_actionsByType[deviceTypeCode(d)] ?? const []);
  } else {
    for (final e in caps.entries) {
      allowed.addAll(e.value.map((a) => a.trim().toUpperCase()));
      final group = e.key.toUpperCase();
      if (group == 'POWER' && !allowed.any(_powerActions.contains)) {
        allowed.addAll(_powerActions);
      }
      if (group == 'COLOR' || group == 'RGB') allowed.add('SET_RGB');
      if (group == 'BRIGHTNESS') allowed.add('SET_BRIGHTNESS');
      if (group == 'CLIMATE' || group == 'TEMPERATURE') {
        allowed.add('SET_TEMPERATURE');
      }
      if (group == 'SPEED' || group == 'FAN') allowed.add('SET_SPEED');
      if (group == 'GATE' || group == 'DOOR' || group == 'CURTAIN') {
        allowed.addAll(const ['OPEN', 'CLOSE', 'STOP']);
      }
    }
  }
  // Đèn trắng không đổi màu được dù backend có khai báo.
  if ((d.rawType ?? '').trim().toUpperCase() == 'LIGHT') {
    allowed.removeAll(const ['SET_RGB', 'SET_COLOR']);
  }
  if (allowed.contains('SET_RGB') || allowed.contains('SET_COLOR')) {
    allowed.addAll(const ['SET_RGB', 'SET_COLOR']);
  }
  // Máy lạnh chỉ hiểu SET_FAN (AUTO/LOW…), quạt chỉ hiểu SET_SPEED (số 1–3): đưa đúng một lệnh.
  if (allowed.remove('SET_SPEED') | allowed.remove('SET_FAN')) {
    allowed.add(_isAc(d) ? 'SET_FAN' : 'SET_SPEED');
  }
  final type = deviceTypeCode(d);
  if (type == 'DOOR') allowed.add('SET_ANGLE');
  if (type == 'TV') {
    allowed.addAll(const ['VOL_UP', 'VOL_DOWN', 'MUTE', 'CH_UP', 'CH_DOWN']);
  }
  if (d.autoLight != null) {
    allowed.addAll(const ['ENABLE_AUTO_LIGHT', 'DISABLE_AUTO_LIGHT']);
  }
  return actionOptions.where((o) => allowed.contains(o.code)).toList();
}

bool _isAc(Device d) {
  final t = deviceTypeCode(d);
  return t == 'AC' || t == 'AIR_CONDITIONER';
}

const _powerActions = ['TURN_ON', 'TURN_OFF', 'TOGGLE'];

const _sensorTypes = [
  'SENSOR',
  'TEMP_HUMID',
  'MOTION',
  'SMOKE',
  'DOOR_SENSOR',
  'WATER_LEAK',
  'DHT',
  'PIR',
  'LDR',
];

bool isSensorDevice(Device d) =>
    d.type == DeviceType.sensor || _sensorTypes.any(deviceTypeCode(d).contains);

bool isControllableDevice(Device d) =>
    !isSensorDevice(d) && d.type != DeviceType.camera;

// ── Điều kiện cảm biến ──────────────────────────────────────────────

class SensorAttribute {
  const SensorAttribute(this.key, this.label, this.unit, {this.isBool = false});

  final String key;
  final String label;
  final String unit;
  final bool isBool;
}

const sensorAttributes = <SensorAttribute>[
  SensorAttribute('temperature', 'Nhiệt độ', '°C'),
  SensorAttribute('humidity', 'Độ ẩm', '%'),
  SensorAttribute('motion', 'Chuyển động', '', isBool: true),
  SensorAttribute('light', 'Ánh sáng', 'lux'),
  // Cảm biến lửa/khói chỉ báo 0/1 (có hoặc không), không có nồng độ.
  SensorAttribute('flame', 'Lửa', '', isBool: true),
  SensorAttribute('smoke', 'Khói', '', isBool: true),
  SensorAttribute('power', 'Công suất', 'W'),
  SensorAttribute('state', 'Trạng thái', '', isBool: true),
];

const kPowerOnOff = SensorAttribute('power', 'Bật / tắt', '', isBool: true);

/// [attributeFor], nhưng 'power' của thiết bị điều khiển là bật/tắt chứ không phải công suất W.
SensorAttribute? attributeOf(Device? d, String key) =>
    attributesFor(d).where((a) => a.key == key.toLowerCase()).firstOrNull ??
    attributeFor(key);

SensorAttribute? attributeFor(String key) {
  for (final a in sensorAttributes) {
    if (a.key == key.toLowerCase()) return a;
  }
  return null;
}

/// Chỉ số phù hợp với loại cảm biến (giống web).
List<SensorAttribute> attributesFor(Device? d) {
  if (d == null) return sensorAttributes;
  final t = deviceTypeCode(d);
  // Đèn, quạt, ổ cắm…: "khi bật / tắt" (power ON/OFF nó báo về), giống web.
  if (isControllableDevice(d) && !t.contains('SENSOR')) {
    return const [kPowerOnOff];
  }
  List<SensorAttribute> only(List<String> keys) =>
      sensorAttributes.where((a) => keys.contains(a.key)).toList();
  if (t.contains('TEMP') || t.contains('DHT')) {
    return only(['temperature', 'humidity']);
  }
  if (t.contains('MOTION') || t.contains('PIR')) return only(['motion']);
  if (t.contains('SMOKE') || t.contains('GAS')) return only(['smoke']);
  if (t.contains('FLAME') || t.contains('FIRE')) return only(['flame']);
  if (t.contains('LIGHT') || t.contains('LDR')) return only(['light']);
  if (t.contains('POWER') || t.contains('ENERGY') || t.contains('SOCKET')) {
    return only(['power', 'state']);
  }
  return sensorAttributes;
}

/// Giá trị đang đo của thiết bị cho chỉ số, để hiện "Hiện tại: …".
String? liveValue(Device? d, String attribute) {
  if (d == null) return null;
  return switch (attribute) {
    'temperature' => d.temperature == null ? null : '${d.temperature}°C',
    'humidity' => d.humidity == null ? null : '${d.humidity}%',
    'power' => d.energyWatts == null ? null : '${d.energyWatts!.round()}W',
    'state' => d.isOn ? 'Bật' : 'Tắt',
    _ => null,
  };
}

/// Chỉ 3 phép so sánh người dùng phổ thông cần (giống web).
const operatorOptions = <(String, String)>[
  ('GT', 'Lớn hơn'),
  ('LT', 'Nhỏ hơn'),
  ('EQ', 'Bằng'),
];

// ── Sự kiện ─────────────────────────────────────────────────────────

class SystemEvent {
  const SystemEvent(this.code, this.name, this.description, this.icon);

  final String code;
  final String name;
  final String description;
  final IconData icon;
}

const systemEvents = <SystemEvent>[
  SystemEvent(
    'EVENT',
    'Thiết bị báo sự kiện',
    'Khi công tắc, rèm, khóa hoặc cổng trong nhà báo có thay đổi',
    LucideIcons500.zap,
  ),
  SystemEvent(
    'DEVICE_STATE_CHANGED',
    'Thiết bị đổi trạng thái',
    'Khi một thiết bị được bật, tắt hoặc đổi chế độ',
    LucideIcons500.radio,
  ),
];

const eventFriendlyNames = <String, String>{
  'DEVICE_STATE_CHANGED': 'thiết bị thay đổi trạng thái',
  'SECURITY_ALERT': 'có cảnh báo an ninh',
  'SECURITY_EVENT': 'có sự kiện an ninh',
  'GAS_LEAK_DETECTED': 'phát hiện rò rỉ khí gas',
  'DOOR_OPENED': 'cửa mở',
  'GATE_OPENED': 'cổng mở',
  'MANUAL_OVERRIDE': 'điều khiển thủ công thiết bị',
  'MOTION_DETECTED': 'phát hiện chuyển động',
  'EVENT': 'thiết bị gửi sự kiện',
  'SENSOR': 'cảm biến gửi dữ liệu',
};

String eventLabel(String code) {
  final t = eventFriendlyNames[code] ?? code;
  return t.isEmpty ? t : '${t[0].toUpperCase()}${t.substring(1)}';
}

// ── Màu ─────────────────────────────────────────────────────────────

const colorSwatches = <(String, String)>[
  ('#ff4d4f', 'Đỏ'),
  ('#faad14', 'Vàng'),
  ('#52c41a', 'Xanh lá'),
  ('#1890ff', 'Xanh dương'),
  ('#722ed1', 'Tím'),
  ('#eb2f96', 'Hồng'),
  ('#ffffff', 'Trắng'),
];

Color? parseHex(String? hex) {
  if (hex == null) return null;
  var h = hex.replaceFirst('#', '');
  if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
  final v = int.tryParse(h, radix: 16);
  return h.length == 6 && v != null ? Color(0xFF000000 | v) : null;
}

/// Tham số màu đầy đủ như web gửi: color, hex và r/g/b.
Map<String, dynamic> colorParams(String hex) {
  final c = parseHex(hex)!;
  return {
    'color': hex,
    'hex': hex,
    'r': (c.r * 255).round(),
    'g': (c.g * 255).round(),
    'b': (c.b * 255).round(),
  };
}

/// Tham số mặc định khi đổi lệnh (giống ActionStepCard của web).
Map<String, dynamic> defaultParamsFor(String code) => switch (code) {
  'SET_BRIGHTNESS' => {'level': 50},
  'SET_RGB' || 'SET_COLOR' => colorParams('#ffc107'),
  'SET_TEMPERATURE' => {'temperature': 26},
  'SET_SPEED' => {'speed': 2},
  'SET_FAN' => {'fan': 'AUTO'},
  'SET_MODE' => {'mode': 'COOL'},
  'SET_ANGLE' => {'angle': 90},
  'SET_STATE' => {'state': 'ON'},
  _ => <String, dynamic>{},
};

const acModes = <(String, String)>[
  ('COOL', 'Làm mát'),
  ('HEAT', 'Sưởi'),
  ('DRY', 'Hút ẩm'),
  ('FAN', 'Quạt'),
];

/// Quạt chỉ có 3 số (firmware giới hạn 0–3), không phải %.
const fanSpeedLevels = <(int, String)>[(1, 'Số 1'), (2, 'Số 2'), (3, 'Số 3')];

/// Tốc độ quạt gió máy lạnh Daikin (lệnh SET_FAN).
const acFanSpeeds = <(String, String)>[
  ('AUTO', 'Tự động'),
  ('QUIET', 'Êm'),
  ('LOW', 'Thấp'),
  ('MID', 'Vừa'),
  ('HIGH', 'Cao'),
  ('TURBO', 'Turbo'),
];

String _labelOf<T>(List<(T, String)> items, Object? v) =>
    items.where((e) => '${e.$1}' == '$v'.toUpperCase()).firstOrNull?.$2 ??
    '${v ?? ''}';

/// Giá trị đã chọn thành chữ, vd. "số 2", "tự động", "45°" (giống web).
String actionValueLabel(String code, Map<String, dynamic> p) => switch (code) {
  'SET_SPEED' => 'số ${p['speed'] ?? 2}',
  'SET_FAN' => _labelOf(acFanSpeeds, p['fan'] ?? 'AUTO').toLowerCase(),
  'SET_MODE' => _labelOf(acModes, p['mode'] ?? 'COOL').toLowerCase(),
  'SET_ANGLE' => '${p['angle'] ?? 90}°',
  _ => '',
};

// ── Mẫu tạo nhanh ───────────────────────────────────────────────────

class AutomationTemplate {
  const AutomationTemplate({
    required this.id,
    required this.name,
    required this.description,
    required this.triggerType,
    required this.icon,
    this.eventCode,
    this.action = 'TURN_ON',
    this.preferDeviceType,
    this.sampleTime,
  });

  final String id;
  final String name;
  final String description;
  final String triggerType;
  final IconData icon;
  final String? eventCode;
  final String action;
  final String? preferDeviceType;
  final TimeOfDay? sampleTime;
}

const automationTemplates = <AutomationTemplate>[
  AutomationTemplate(
    id: 'motion-light',
    name: 'Bật đèn khi có chuyển động',
    description: 'Phát hiện có người, tự động bật đèn chiếu sáng',
    triggerType: 'SENSOR',
    icon: LucideIcons500.footprints,
  ),
  AutomationTemplate(
    id: 'door-ac',
    name: 'Tắt điều hòa khi có sự kiện mở cửa',
    description: 'Nhận sự kiện mở cửa, tự động tắt điều hòa tiết kiệm điện',
    triggerType: 'EVENT',
    icon: LucideIcons500.doorClosed,
    eventCode: 'EVENT',
    action: 'TURN_OFF',
  ),
  AutomationTemplate(
    id: 'evening-lights',
    name: 'Bật đèn lúc 18:00',
    description: 'Hằng ngày lúc 18:00, tự động bật đèn phòng khách',
    triggerType: 'SCHEDULE',
    icon: LucideIcons500.clock,
    preferDeviceType: 'LIGHT',
    sampleTime: TimeOfDay(hour: 18, minute: 0),
  ),
];

/// Kiểm tra trước khi lưu; null = lưu được (giống validateRuleDraft của web).
String? validateRuleDraft({
  required String name,
  required String triggerType,
  required List<({String? deviceId, String? groupId, Object? expectedValue})>
  conditions,
  required List<
    ({
      String action,
      String? deviceId,
      String? sceneId,
      String? groupId,
      Object? seconds,
    })
  >
  actions,
  required int activeScheduleCount,
}) {
  if (name.trim().isEmpty) return 'Nhập tên quy tắc (tối đa 40 ký tự)';
  if (triggerType == 'SCHEDULE' && activeScheduleCount == 0) {
    return 'Thêm ít nhất 1 giờ chạy';
  }
  if (triggerType == 'SENSOR') {
    if (conditions.isEmpty) return 'Thêm ít nhất 1 điều kiện cho cảm biến';
    if (conditions.any(
      (c) => c.groupId != null ? c.groupId!.isEmpty : c.deviceId == null,
    )) {
      return 'Chọn thiết bị hoặc nhóm cho điều kiện';
    }
  }
  if (triggerType == 'EVENT' &&
      (conditions.isEmpty ||
          '${conditions.first.expectedValue ?? ''}'.isEmpty)) {
    return 'Chọn sự kiện kích hoạt';
  }
  if (actions.isEmpty) return 'Thêm ít nhất 1 hành động thực thi';
  if (actions.every((a) => a.action == kDelayAction)) {
    return 'Thêm ít nhất 1 hành động ngoài bước chờ';
  }
  final incomplete = actions.any((a) {
    if (a.action == kDelayAction) {
      return !((num.tryParse('${a.seconds}') ?? 0) >= 1);
    }
    if (a.action == 'EXECUTE_SCENE') return a.sceneId == null;
    return a.groupId != null ? a.groupId!.isEmpty : a.deviceId == null;
  });
  if (incomplete) return 'Chọn thiết bị, nhóm hoặc kịch bản cho hành động';
  return null;
}

// ── Trùng / mâu thuẫn trong một quy tắc (giống findRuleConflict của web) ──

// Các lệnh cùng chỉnh một thứ trên thiết bị: hai lệnh trước bước chờ là trùng hoặc mâu thuẫn.
const _commandGroups = {
  'TURN_ON': 'power',
  'TURN_OFF': 'power',
  'TOGGLE': 'power',
  'SET_POWER': 'power',
  'OPEN': 'aperture',
  'CLOSE': 'aperture',
  'STOP': 'aperture',
  'SET_ANGLE': 'aperture',
  'ENABLE_AUTO_LIGHT': 'autoLight',
  'DISABLE_AUTO_LIGHT': 'autoLight',
  'SET_RGB': 'color',
  'SET_COLOR': 'color',
  'SET_SPEED': 'speed',
  'SET_FAN': 'speed',
};

String _target({String? deviceId, String? groupId, String? sceneId}) =>
    groupId != null
    ? 'group:$groupId'
    : sceneId != null
    ? 'scene:$sceneId'
    : 'device:${deviceId ?? ''}';

String _sortedParams(Map<String, dynamic> p) =>
    (p.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
        .map((e) => '${e.key}=${e.value}')
        .join('&');

/// Điều kiện lặp, lệnh lặp/mâu thuẫn trên cùng thiết bị trước bước chờ, hoặc
/// bật/tắt chính thiết bị đang làm điều kiện (quy tắc tự kích hoạt lại).
String? findRuleConflict(
  List<RuleCondition> conditions,
  List<RuleAction> actions,
) {
  String condKey(RuleCondition c) =>
      '${_target(deviceId: c.deviceId, groupId: c.groupId)}|'
      '${c.attribute.toLowerCase()}|${c.operator}|${c.expectedValue}';
  for (var i = 0; i < conditions.length; i++) {
    final first = conditions.indexWhere(
      (c) => condKey(c) == condKey(conditions[i]),
    );
    if (first < i) return 'Điều kiện ${i + 1} trùng với điều kiện ${first + 1}';
  }

  String actTarget(RuleAction a) =>
      _target(deviceId: a.deviceId, groupId: a.groupId, sceneId: a.sceneId);
  var segmentStart = 0;
  for (var i = 0; i < actions.length; i++) {
    final act = actions[i];
    if (act.action == kDelayAction) {
      segmentStart = i + 1;
      continue;
    }
    final group = _commandGroups[act.action] ?? act.action;
    for (var j = segmentStart; j < i; j++) {
      final prev = actions[j];
      if (actTarget(prev) != actTarget(act) ||
          (_commandGroups[prev.action] ?? prev.action) != group) {
        continue;
      }
      return prev.action == act.action &&
              _sortedParams(prev.parameters) == _sortedParams(act.parameters)
          ? 'Hành động ${i + 1} trùng với hành động ${j + 1}'
          : 'Hành động ${i + 1} mâu thuẫn với hành động ${j + 1} trên cùng thiết bị. '
                'Thêm bước chờ ở giữa nếu muốn chạy lần lượt';
    }
    if (group == 'power') {
      final watched = conditions.indexWhere(
        (c) =>
            const ['power', 'state'].contains(c.attribute.toLowerCase()) &&
            _target(deviceId: c.deviceId, groupId: c.groupId) == actTarget(act),
      );
      if (watched >= 0) {
        return 'Hành động ${i + 1} bật/tắt chính thiết bị ở điều kiện ${watched + 1}, '
            'quy tắc sẽ tự kích hoạt lại hoặc không có tác dụng';
      }
    }
  }
  return null;
}

// ── Thời gian: bước chờ, tự tắt, đúng liên tục (giống web ruleTiming.ts) ──

const kDelayAction = 'DELAY';
const kAutoOffKey = 'autoOffSeconds';
const kMaxDelaySeconds = 3600;
const kMaxAutoOffSeconds = 24 * 3600;
const kMaxHoldSeconds = 3600;

/// "45 giây", "2 phút", "1 giờ 30 phút".
String formatDuration(num totalSeconds) {
  final s = totalSeconds.round().clamp(0, 1 << 31);
  final parts = [
    if (s ~/ 3600 > 0) '${s ~/ 3600} giờ',
    if (s % 3600 ~/ 60 > 0) '${s % 3600 ~/ 60} phút',
    if (s % 60 > 0) '${s % 60} giây',
  ];
  return parts.isEmpty ? '0 giây' : parts.join(' ');
}

/// Lệnh tự hoàn tác được và từ để gọi việc đó; null = không có.
String? autoOffVerb(String action, [Map<String, dynamic> params = const {}]) {
  if (action == 'TURN_ON' || action == 'POWER_ON') return 'Tự tắt';
  if (action == 'SET_POWER' &&
      params['power'] != false &&
      params['power'] != 'OFF') {
    return 'Tự tắt';
  }
  if (action == 'OPEN' || action == 'GATE_OPEN') return 'Tự đóng';
  return null;
}
