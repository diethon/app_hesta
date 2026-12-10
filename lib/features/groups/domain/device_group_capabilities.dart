import 'package:flutter/material.dart';

import '../../devices/domain/device.dart';
import 'device_group.dart';

const Set<String> kKnownNonAcTypes = {
  'LIGHT',
  'LED_RGB',
  'SMART_PLUG',
  'TEMP_HUMID_SENSOR',
  'MOTION_SENSOR',
  'SMOKE_SENSOR',
  'FLAME_SENSOR',
  'GATE',
  'GATE_MOTOR',
  'ROLLING_DOOR',
  'DOOR',
  'CURTAIN',
  'CAMERA_AI',
  'LUX_SENSOR',
  'FAN',
  'WATER_PUMP',
  'TV',
};

const Set<String> kApertureDeviceTypes = {
  'DOOR',
  'ROLLING_DOOR',
  'GATE',
  'GATE_MOTOR',
  'CURTAIN',
};

class GroupRgbPreset {
  const GroupRgbPreset({required this.hex, required this.label});

  final String hex;
  final String label;
}

const List<GroupRgbPreset> kGroupRgbPresets = [
  GroupRgbPreset(hex: '#ffe4b5', label: 'Vàng ấm'),
  GroupRgbPreset(hex: '#f59e0b', label: 'Hổ phách'),
  GroupRgbPreset(hex: '#ef4444', label: 'Đỏ'),
  GroupRgbPreset(hex: '#ec4899', label: 'Hồng'),
  GroupRgbPreset(hex: '#8b5cf6', label: 'Tím'),
  GroupRgbPreset(hex: '#3b82f6', label: 'Xanh dương'),
  GroupRgbPreset(hex: '#10b981', label: 'Xanh ngọc'),
];

class GroupAcModeOption {
  const GroupAcModeOption({required this.code, required this.label});

  final String code;
  final String label;
}

const List<GroupAcModeOption> kGroupAcModes = [
  GroupAcModeOption(code: 'COOL', label: 'Lạnh'),
  GroupAcModeOption(code: 'DRY', label: 'Hút ẩm'),
  GroupAcModeOption(code: 'HEAT', label: 'Sưởi'),
  GroupAcModeOption(code: 'AUTO', label: 'Tự động'),
];

const List<int> kGroupBrightnessPresets = [25, 50, 75, 100];
const List<int> kGroupFanSpeeds = [1, 2, 3];

enum GroupDeviceCategory {
  light,
  ledRgb,
  airConditioner,
  fan,
  tv,
  waterPump,
  aperture,
  switchPlug,
  none,
}

const List<GroupDeviceCategory> kSelectableGroupCategories = [
  GroupDeviceCategory.light,
  GroupDeviceCategory.ledRgb,
  GroupDeviceCategory.airConditioner,
  GroupDeviceCategory.fan,
  GroupDeviceCategory.tv,
  GroupDeviceCategory.waterPump,
  GroupDeviceCategory.aperture,
  GroupDeviceCategory.switchPlug,
];

class GroupCategoryMeta {
  const GroupCategoryMeta({
    required this.label,
    required this.shortLabel,
    required this.hintText,
    required this.icon,
    required this.bgColor,
    required this.fgColor,
    required this.borderColor,
  });

  final String label;
  final String shortLabel;
  final String hintText;
  final IconData icon;
  final Color bgColor;
  final Color fgColor;
  final Color borderColor;
}

const Map<GroupDeviceCategory, GroupCategoryMeta> kGroupCategoryMeta = {
  GroupDeviceCategory.light: GroupCategoryMeta(
    label: 'Đèn chiếu sáng',
    shortLabel: 'Đèn',
    hintText:
        'Nhóm Đèn chiếu sáng — chỉnh Bật/Tắt & Độ sáng chung (khi mọi đèn cùng hỗ trợ).',
    icon: Icons.lightbulb_outline_rounded,
    bgColor: Color(0xFFFFFBEB),
    fgColor: Color(0xFF92400E),
    borderColor: Color(0x73D97706),
  ),
  GroupDeviceCategory.ledRgb: GroupCategoryMeta(
    label: 'Đèn LED RGB',
    shortLabel: 'Đèn LED RGB',
    hintText: 'Nhóm Đèn LED RGB — chỉnh Bật/Tắt, Độ sáng & Bảng màu RGB chung.',
    icon: Icons.palette_outlined,
    bgColor: Color(0xFFFDF2F8),
    fgColor: Color(0xFFBE185D),
    borderColor: Color(0x73EC4899),
  ),
  GroupDeviceCategory.airConditioner: GroupCategoryMeta(
    label: 'Điều hòa',
    shortLabel: 'Điều hòa',
    hintText:
        'Nhóm Điều hòa — chỉnh Bật/Tắt, Nhiệt độ (°C) & Chế độ (Lạnh/Hút ẩm/Sưởi/Tự động) hàng loạt.',
    icon: Icons.ac_unit_rounded,
    bgColor: Color(0xFFF0F9FF),
    fgColor: Color(0xFF0369A1),
    borderColor: Color(0x730EA5E9),
  ),
  GroupDeviceCategory.fan: GroupCategoryMeta(
    label: 'Quạt',
    shortLabel: 'Quạt',
    hintText: 'Nhóm Quạt — chỉnh Bật/Tắt & Tốc độ Mức 1 / 2 / 3 hàng loạt.',
    icon: Icons.air_rounded,
    bgColor: Color(0xFFECFEFF),
    fgColor: Color(0xFF0E7490),
    borderColor: Color(0x7306B6D4),
  ),
  GroupDeviceCategory.tv: GroupCategoryMeta(
    label: 'TV',
    shortLabel: 'TV',
    hintText: 'Nhóm TV — Bật/Tắt đồng loạt các TV trong nhóm.',
    icon: Icons.tv_rounded,
    bgColor: Color(0xFFEEF2FF),
    fgColor: Color(0xFF4338CA),
    borderColor: Color(0x736366F1),
  ),
  GroupDeviceCategory.waterPump: GroupCategoryMeta(
    label: 'Máy bơm',
    shortLabel: 'Máy bơm',
    hintText: 'Nhóm Máy bơm — Bật/Tắt đồng loạt các máy bơm trong nhóm.',
    icon: Icons.water_drop_outlined,
    bgColor: Color(0xFFEFF6FF),
    fgColor: Color(0xFF1D4ED8),
    borderColor: Color(0x733B82F6),
  ),
  GroupDeviceCategory.aperture: GroupCategoryMeta(
    label: 'Rèm & Cửa',
    shortLabel: 'Rèm & Cửa',
    hintText:
        'Nhóm Rèm & Cửa — Mở / Dừng / Đóng đồng loạt theo hệ lệnh Đóng/Mở.',
    icon: Icons.sensor_door_outlined,
    bgColor: Color(0xFFF5F3FF),
    fgColor: Color(0xFF6D28D9),
    borderColor: Color(0x738B5CF6),
  ),
  GroupDeviceCategory.switchPlug: GroupCategoryMeta(
    label: 'Công tắc / Ổ cắm',
    shortLabel: 'Công tắc',
    hintText: 'Nhóm Công tắc / Ổ cắm — Bật/Tắt đồng loạt.',
    icon: Icons.power_outlined,
    bgColor: Color(0xFFF1F5F9),
    fgColor: Color(0xFF334155),
    borderColor: Color(0x9994A3B8),
  ),
};

bool isGroupNonControllable(Device d) {
  final upper = (d.rawType ?? '').trim().toUpperCase();
  if (upper.contains('SENSOR') || upper == 'CAMERA' || upper == 'CAMERA_AI') {
    return true;
  }
  if (upper.isEmpty &&
      (d.type == DeviceType.sensor || d.type == DeviceType.camera)) {
    return true;
  }
  final access = (d.accessLevel ?? '').trim().toUpperCase();
  return access == 'VIEW' || access == 'NONE';
}

bool _hasGateCapability(Device d) {
  final caps = d.capabilities;
  if (caps == null || caps.isEmpty) return false;
  for (final entry in caps.entries) {
    final k = entry.key.trim().toUpperCase();
    if (k == 'GATE' || k == 'DOOR') return true;
    for (final act in entry.value) {
      final a = act.trim().toUpperCase();
      if (a == 'OPEN' || a == 'CLOSE' || a == 'STOP') return true;
    }
  }
  return false;
}

bool isGroupApertureDevice(Device d) {
  if (isGroupNonControllable(d)) return false;
  final upper = (d.rawType ?? '').trim().toUpperCase();
  if (kApertureDeviceTypes.contains(upper) || _hasGateCapability(d)) {
    return true;
  }
  if (upper.isEmpty && d.isGate) return true;
  return false;
}

bool isGroupColorDevice(Device d) {
  if (isGroupNonControllable(d) || isGroupApertureDevice(d)) return false;
  final upper = (d.rawType ?? '').trim().toUpperCase();
  if (upper.isNotEmpty) {
    return upper == 'LED_RGB';
  }
  return d.type == DeviceType.ledRgb;
}

bool isGroupAcDevice(Device d) {
  if (isGroupNonControllable(d) || isGroupApertureDevice(d)) return false;
  final upper = (d.rawType ?? '').trim().toUpperCase();
  if (upper == 'AIR_CONDITIONER') return true;
  if (upper.isNotEmpty && kKnownNonAcTypes.contains(upper)) {
    return false;
  }
  if (upper.isEmpty && d.type == DeviceType.thermostat) return true;

  final nameLower = d.name.toLowerCase();
  if (nameLower.contains('điều hòa') ||
      nameLower.contains('máy lạnh') ||
      nameLower.contains('air conditioner') ||
      nameLower.contains('thermostat') ||
      nameLower.contains('daikin') ||
      nameLower.contains('panasonic') ||
      nameLower.contains('casper') ||
      nameLower.contains('lg ac')) {
    return true;
  }

  final caps = d.capabilities;
  if (caps != null && caps.isNotEmpty) {
    for (final actions in caps.values) {
      for (final act in actions) {
        final a = act.trim().toUpperCase();
        if (a == 'SET_TEMPERATURE' ||
            a == 'SET_MODE' ||
            a == 'SET_FAN' ||
            a == 'SET_SWING') {
          return true;
        }
      }
    }
  }
  return false;
}

bool isGroupFanDevice(Device d) {
  if (isGroupNonControllable(d) || isGroupApertureDevice(d)) return false;
  final upper = (d.rawType ?? '').trim().toUpperCase();
  if (upper.isNotEmpty) {
    return upper == 'FAN' || upper == 'SMART_FAN';
  }
  return d.type == DeviceType.fan;
}

bool isGroupTvDevice(Device d) {
  if (isGroupNonControllable(d) || isGroupApertureDevice(d)) return false;
  final upper = (d.rawType ?? '').trim().toUpperCase();
  if (upper.isNotEmpty) {
    return upper == 'TV' || upper == 'SMART_TV';
  }
  return d.type == DeviceType.tv;
}

bool isGroupWaterPumpDevice(Device d) {
  if (isGroupNonControllable(d) || isGroupApertureDevice(d)) return false;
  final upper = (d.rawType ?? '').trim().toUpperCase();
  if (upper.isNotEmpty) {
    return upper == 'WATER_PUMP';
  }
  return d.type == DeviceType.waterPump;
}

bool isGroupDimmableDevice(Device d) {
  if (isGroupNonControllable(d) || isGroupApertureDevice(d)) return false;
  final caps = d.capabilities;
  if (caps != null && caps.isNotEmpty) {
    for (final entry in caps.entries) {
      if (entry.key.trim().toUpperCase() == 'BRIGHTNESS') return true;
      for (final act in entry.value) {
        if (act.trim().toUpperCase() == 'SET_BRIGHTNESS') return true;
      }
    }
    return false;
  }
  if (isGroupAcDevice(d)) return false;
  final upper = (d.rawType ?? '').trim().toUpperCase();
  if (upper.isNotEmpty) {
    return upper == 'LED_RGB' || upper == 'LIGHT' || upper == 'LED';
  }
  return d.type == DeviceType.light || d.type == DeviceType.ledRgb;
}

bool isGroupPowerDevice(Device d) {
  if (isGroupNonControllable(d) || isGroupApertureDevice(d)) return false;
  return true;
}

GroupDeviceCategory getGroupDeviceCategory(Device d) {
  if (isGroupNonControllable(d)) return GroupDeviceCategory.none;
  if (isGroupApertureDevice(d)) return GroupDeviceCategory.aperture;
  if (isGroupColorDevice(d)) return GroupDeviceCategory.ledRgb;
  if (isGroupAcDevice(d)) return GroupDeviceCategory.airConditioner;
  if (isGroupFanDevice(d)) return GroupDeviceCategory.fan;
  if (isGroupTvDevice(d)) return GroupDeviceCategory.tv;
  if (isGroupWaterPumpDevice(d)) return GroupDeviceCategory.waterPump;
  final upper = (d.rawType ?? '').trim().toUpperCase();
  if (upper.contains('LIGHT') ||
      upper.contains('LAMP') ||
      upper.contains('BULB') ||
      upper.contains('DIMMER') ||
      isGroupDimmableDevice(d) ||
      (upper.isEmpty && d.type == DeviceType.light)) {
    return GroupDeviceCategory.light;
  }
  return GroupDeviceCategory.switchPlug;
}

class GroupSelectionCategoryInfo {
  const GroupSelectionCategoryInfo({
    this.lockedCategory,
    this.hasMixedCategoryConflict = false,
    this.categoriesPresent = const [],
  });

  final GroupDeviceCategory? lockedCategory;
  final bool hasMixedCategoryConflict;
  final List<GroupDeviceCategory> categoriesPresent;
}

GroupSelectionCategoryInfo getSelectionDeviceCategory(
  List<Device> selectedMembers,
) {
  final seen = <GroupDeviceCategory>{};
  for (final member in selectedMembers) {
    final cat = getGroupDeviceCategory(member);
    if (cat != GroupDeviceCategory.none) {
      seen.add(cat);
    }
  }
  final categoriesPresent = [
    for (final cat in kSelectableGroupCategories)
      if (seen.contains(cat)) cat,
  ];
  if (categoriesPresent.length > 1) {
    return GroupSelectionCategoryInfo(
      hasMixedCategoryConflict: true,
      categoriesPresent: categoriesPresent,
    );
  }
  if (categoriesPresent.length == 1) {
    return GroupSelectionCategoryInfo(
      lockedCategory: categoriesPresent.first,
      categoriesPresent: categoriesPresent,
    );
  }
  return const GroupSelectionCategoryInfo();
}

bool isDeviceCompatibleWithSelection(Device d, List<Device> selectedMembers) {
  final deviceCategory = getGroupDeviceCategory(d);
  if (deviceCategory == GroupDeviceCategory.none) return false;
  final selection = getSelectionDeviceCategory(selectedMembers);
  if (selection.hasMixedCategoryConflict) return false;
  if (selection.lockedCategory == null) return true;
  return deviceCategory == selection.lockedCategory;
}

class GroupCapabilitySummary {
  const GroupCapabilitySummary({
    required this.powerCount,
    required this.dimmableCount,
    required this.colorCount,
    required this.fanCount,
    required this.acCount,
    required this.apertureCount,
    required this.onlineCount,
    required this.nonControllableCount,
    required this.hasPower,
    required this.hasBrightness,
    required this.hasColor,
    required this.hasFanSpeed,
    required this.hasAcControl,
    required this.hasAperture,
  });

  final int powerCount;
  final int dimmableCount;
  final int colorCount;
  final int fanCount;
  final int acCount;
  final int apertureCount;
  final int onlineCount;
  final int nonControllableCount;
  final bool hasPower;
  final bool hasBrightness;
  final bool hasColor;
  final bool hasFanSpeed;
  final bool hasAcControl;
  final bool hasAperture;
}

GroupCapabilitySummary analyzeGroupCapabilities(List<Device> members) {
  var powerCount = 0;
  var dimmableCount = 0;
  var colorCount = 0;
  var fanCount = 0;
  var acCount = 0;
  var apertureCount = 0;
  var onlineCount = 0;
  var nonControllableCount = 0;

  for (final member in members) {
    if (member.status == DeviceStatus.online) {
      onlineCount += 1;
    }
    if (isGroupNonControllable(member)) {
      nonControllableCount += 1;
      continue;
    }
    if (isGroupApertureDevice(member)) {
      apertureCount += 1;
      continue;
    }
    powerCount += 1;
    if (isGroupDimmableDevice(member)) dimmableCount += 1;
    if (isGroupColorDevice(member)) colorCount += 1;
    if (isGroupFanDevice(member)) fanCount += 1;
    if (isGroupAcDevice(member)) acCount += 1;
  }

  return GroupCapabilitySummary(
    powerCount: powerCount,
    dimmableCount: dimmableCount,
    colorCount: colorCount,
    fanCount: fanCount,
    acCount: acCount,
    apertureCount: apertureCount,
    onlineCount: onlineCount,
    nonControllableCount: nonControllableCount,
    hasPower: powerCount > 0,
    hasBrightness: members.isNotEmpty && dimmableCount == members.length,
    hasColor: members.isNotEmpty && colorCount == members.length,
    hasFanSpeed: members.isNotEmpty && fanCount == members.length,
    hasAcControl: members.isNotEmpty && acCount == members.length,
    hasAperture: apertureCount > 0,
  );
}

List<Device> resolveGroupMembers(DeviceGroup group, List<Device> allDevices) {
  final byId = {for (final d in allDevices) d.id: d};
  if (group.devices.isNotEmpty) {
    return [for (final member in group.devices) byId[member.id] ?? member];
  }
  return [
    for (final id in group.deviceIds)
      if (byId.containsKey(id)) byId[id]!,
  ];
}

Color? parseHexColor(String? hex) {
  if (hex == null) return null;
  final clean = hex.trim().replaceFirst('#', '');
  if (clean.length != 6) return null;
  final parsed = int.tryParse(clean, radix: 16);
  if (parsed == null) return null;
  return Color(0xFF000000 | parsed);
}

String colorToHex(Color color) {
  final r = (color.r * 255)
      .round()
      .clamp(0, 255)
      .toRadixString(16)
      .padLeft(2, '0');
  final g = (color.g * 255)
      .round()
      .clamp(0, 255)
      .toRadixString(16)
      .padLeft(2, '0');
  final b = (color.b * 255)
      .round()
      .clamp(0, 255)
      .toRadixString(16)
      .padLeft(2, '0');
  return '#$r$g$b'.toLowerCase();
}

String normalizeGroupSearchText(String input) {
  const withDiacritics =
      'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ'
      'ÀÁẠẢÃÂẦẤẬẨẪĂẰẮẶẲẴÈÉẸẺẼÊỀẾỆỂỄÌÍỊỈĨÒÓỌỎÕÔỒỐỘỔỖƠỜỚỢỞỠÙÚỤỦŨƯỪỨỰỬỮỲÝỴỶỸĐ';
  const without =
      'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd'
      'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
  final buffer = StringBuffer();
  for (final codeUnit in input.trim().codeUnits) {
    final ch = String.fromCharCode(codeUnit);
    final idx = withDiacritics.indexOf(ch);
    buffer.write(idx >= 0 ? without[idx] : ch.toLowerCase());
  }
  return buffer.toString();
}
