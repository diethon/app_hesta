import 'package:flutter/material.dart';

enum DeviceType {
  light,
  ledRgb,
  thermostat,
  lock,
  speaker,
  camera,
  fan,
  sensor,
  waterPump,
  tv,

  /// Máy tính / laptop có cài HestaSmartHomePcService: báo bật / tắt và nhận
  /// lệnh tắt máy từ xa (không bật được từ xa).
  computer,
}

enum DeviceStatus { online, offline }

class Device {
  const Device({
    required this.id,
    required this.name,
    required this.roomId,
    required this.type,
    required this.status,
    required this.isOn,
    this.brightness,
    this.temperature,
    this.humidity,
    this.energyWatts,
    this.subtitle,
    this.isFavorite = false,
    this.r,
    this.g,
    this.b,
    this.acMode,
    this.acFan,
    this.acSwing,
    this.timerEnabled,
    this.timerHour,
    this.timerHalfHour,
    this.rawType,
    this.gateState,
    this.autoLight,
    this.manualOverrideUntil,
    this.manualOverrideActive,
    this.switchCycles,
    this.maxRatedCycles,
    this.healthPercent,
    this.uptimePercent,
    this.chatteringWarning,
    this.safetyTripped,
    this.capabilities,
  });

  final String id;
  final String name;
  final String roomId;
  final DeviceType type;
  final DeviceStatus status;
  final bool isOn;
  final int? brightness;
  final int? temperature;
  final int? humidity;
  final double? energyWatts;
  final String? subtitle;
  final bool isFavorite;

  // Thuộc tính RGB LED
  final int? r;
  final int? g;
  final int? b;

  // Thuộc tính Điều hòa (AC)
  final String? acMode;
  final String? acFan;
  final bool? acSwing;
  final bool? timerEnabled;
  final int? timerHour;
  final bool? timerHalfHour;
  final String? rawType;

  /// Lệnh backend khai báo cho thiết bị, theo nhóm (POWER: [TURN_ON, …]); null nếu backend không gửi.
  final Map<String, List<String>>? capabilities;

  // Thuộc tính Cổng / Cửa cuốn (Gate / Rolling Door)
  final String? gateState;

  /// Có khi thiết bị là đèn garage hỗ trợ tự sáng khi có người.
  final bool? autoLight;

  /// Máy tính đang tắt thì không nhận được lệnh (agent chạy trên chính máy đó)
  /// → chỉ cho tắt từ xa, không cho bật.
  bool get canPowerOnRemotely => type != DeviceType.computer;

  /// TV và điều hoà điều khiển qua hồng ngoại: không có phản hồi trạng thái
  /// thật (có thể bật bằng remote rời) nên [isOn] không đáng tin. Giao diện
  /// không hiện chữ bật / tắt, model 3D luôn vẽ ở trạng thái bật và mọi điều
  /// khiển luôn dùng được.
  bool get hasUnknownPowerState =>
      type == DeviceType.tv || type == DeviceType.thermostat;

  bool get isGate {
    final raw = (rawType ?? '').toUpperCase();
    if (raw.contains('GATE') ||
        raw.contains('ROLLING_DOOR') ||
        raw.contains('DOOR') ||
        raw.contains('CURTAIN')) {
      return true;
    }
    final n = name.toLowerCase();
    final i = id.toLowerCase();
    return n.contains('cổng') ||
        n.contains('cửa cuốn') ||
        n.contains('rèm') ||
        n.contains('gate') ||
        i.contains('gate');
  }

  String get apertureLabel {
    final raw = (rawType ?? '').toUpperCase();
    if (raw.contains('ROLLING_DOOR')) return 'cửa cuốn';
    if (raw.contains('CURTAIN')) return 'rèm cửa';
    if (raw == 'DOOR') return 'cửa';
    return 'cổng';
  }

  /// Cửa cuốn / cổng (ROLLING_DOOR, GATE...). Khác với cửa ra vào (DOOR) dù cả hai
  /// đều điều khiển kiểu mở / đóng / dừng ([isGate]).
  bool get isRollingDoor {
    if (!isGate) return false;
    final raw = (rawType ?? '').toUpperCase();
    final n = name.toLowerCase();
    final i = id.toLowerCase();
    if (raw.contains('CURTAIN')) return false;
    if (raw.contains('ROLLING') ||
        raw.contains('SHUTTER') ||
        raw.contains('GATE') ||
        n.contains('cửa cuốn') ||
        n.contains('rolling') ||
        n.contains('cổng') ||
        n.contains('gate') ||
        i.contains('rolling') ||
        i.contains('gate')) {
      return true;
    }
    return false;
  }

  /// Cửa ra vào (DOOR, MAIN_DOOR...): không phải cửa cuốn, không phải rèm.
  bool get isDoor {
    if (!isGate || isRollingDoor) return false;
    return (rawType ?? '').toUpperCase().contains('DOOR') ||
        name.toLowerCase().contains('cửa');
  }

  /// Tên gọi tiếng Việt cho cổng / cửa / cửa cuốn / rèm (dùng trong nhãn nút).
  String get gateNoun {
    final raw = (rawType ?? '').toUpperCase();
    if (raw.contains('CURTAIN')) return 'rèm';
    if (isRollingDoor) {
      final n = name.toLowerCase();
      return raw.contains('GATE') || n.contains('cổng') || n.contains('gate')
          ? 'cổng'
          : 'cửa cuốn';
    }
    if (isDoor) return 'cửa';
    return 'cổng';
  }

  // PHO-043: Manual Override (Khóa tự động hóa 30 phút)
  final String? manualOverrideUntil;
  final bool? manualOverrideActive;

  // PHO-034 & PHO-042: Sức khỏe phần cứng & Tuổi thọ Relay
  final int? switchCycles;
  final int? maxRatedCycles;
  final double? healthPercent;
  final double? uptimePercent;
  final bool? chatteringWarning;
  final bool? safetyTripped;

  bool get isOverrideActive {
    if (manualOverrideActive == true) return true;
    if (manualOverrideUntil == null || manualOverrideUntil!.isEmpty) {
      return false;
    }
    final dt = DateTime.tryParse(manualOverrideUntil!);
    return dt != null && dt.isAfter(DateTime.now());
  }

  double get calculatedHealthPercent {
    if (healthPercent != null) return healthPercent!;
    if (switchCycles != null && maxRatedCycles != null && maxRatedCycles! > 0) {
      final val = ((1.0 - (switchCycles! / maxRatedCycles!)) * 100).clamp(
        0.0,
        100.0,
      );
      return double.parse(val.toStringAsFixed(1));
    }
    return 100.0;
  }

  Duration get overrideRemaining {
    if (manualOverrideUntil == null || manualOverrideUntil!.isEmpty) {
      return Duration.zero;
    }
    final dt = DateTime.tryParse(manualOverrideUntil!);
    if (dt == null) return Duration.zero;
    final diff = dt.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  String get formattedOverrideTime {
    final rem = overrideRemaining;
    final m = rem.inMinutes;
    final s = rem.inSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  Color? get rgbColor {
    if (r == null || g == null || b == null) return null;
    return Color.fromARGB(
      255,
      r!.clamp(0, 255),
      g!.clamp(0, 255),
      b!.clamp(0, 255),
    );
  }

  Device copyWith({
    String? name,
    String? roomId,
    DeviceStatus? status,
    bool? isOn,
    int? brightness,
    int? temperature,
    int? humidity,
    double? energyWatts,
    String? subtitle,
    bool? isFavorite,
    int? r,
    int? g,
    int? b,
    String? acMode,
    String? acFan,
    bool? acSwing,
    bool? timerEnabled,
    int? timerHour,
    bool? timerHalfHour,
    String? rawType,
    String? gateState,
    bool? autoLight,
    String? manualOverrideUntil,
    bool? manualOverrideActive,
    int? switchCycles,
    int? maxRatedCycles,
    double? healthPercent,
    double? uptimePercent,
    bool? chatteringWarning,
    bool? safetyTripped,
  }) {
    return Device(
      id: id,
      name: name ?? this.name,
      roomId: roomId ?? this.roomId,
      type: type,
      status: status ?? this.status,
      isOn: isOn ?? this.isOn,
      brightness: brightness ?? this.brightness,
      temperature: temperature ?? this.temperature,
      humidity: humidity ?? this.humidity,
      energyWatts: energyWatts ?? this.energyWatts,
      subtitle: subtitle ?? this.subtitle,
      isFavorite: isFavorite ?? this.isFavorite,
      r: r ?? this.r,
      g: g ?? this.g,
      b: b ?? this.b,
      acMode: acMode ?? this.acMode,
      acFan: acFan ?? this.acFan,
      acSwing: acSwing ?? this.acSwing,
      timerEnabled: timerEnabled ?? this.timerEnabled,
      timerHour: timerHour ?? this.timerHour,
      timerHalfHour: timerHalfHour ?? this.timerHalfHour,
      rawType: rawType ?? this.rawType,
      gateState: gateState ?? this.gateState,
      autoLight: autoLight ?? this.autoLight,
      manualOverrideUntil: manualOverrideUntil ?? this.manualOverrideUntil,
      manualOverrideActive: manualOverrideActive ?? this.manualOverrideActive,
      switchCycles: switchCycles ?? this.switchCycles,
      maxRatedCycles: maxRatedCycles ?? this.maxRatedCycles,
      healthPercent: healthPercent ?? this.healthPercent,
      uptimePercent: uptimePercent ?? this.uptimePercent,
      chatteringWarning: chatteringWarning ?? this.chatteringWarning,
      safetyTripped: safetyTripped ?? this.safetyTripped,
      capabilities: capabilities,
    );
  }
}

/// Điểm dữ liệu trạng thái theo từng giờ trong ngày (24h timeline).
class UptimeTimelinePoint {
  const UptimeTimelinePoint({
    required this.hour,
    required this.state,
    required this.durationSeconds,
  });

  final int hour;
  final String state;
  final int durationSeconds;

  factory UptimeTimelinePoint.fromJson(Map<String, dynamic> json) {
    return UptimeTimelinePoint(
      hour: (json['hour'] as num?)?.toInt() ?? 0,
      state: (json['state'] ?? 'OFF').toString(),
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Thống kê độ sẵn sàng Uptime và timeline 24h của thiết bị (`UC-MON-02`).
class DeviceUptimeInfo {
  const DeviceUptimeInfo({
    required this.uptimePercent,
    required this.totalHours,
    required this.onHours,
    required this.offHours,
    required this.timelinePoints,
  });

  final double uptimePercent;
  final double totalHours;
  final double onHours;
  final double offHours;
  final List<UptimeTimelinePoint> timelinePoints;

  factory DeviceUptimeInfo.fromJson(Map<String, dynamic> json) {
    final rawPoints = json['timelinePoints'];
    final points = rawPoints is List
        ? rawPoints
              .whereType<Map>()
              .map(
                (item) => UptimeTimelinePoint.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList()
        : const <UptimeTimelinePoint>[];

    return DeviceUptimeInfo(
      uptimePercent: (json['uptimePercent'] as num?)?.toDouble() ?? 0.0,
      totalHours: (json['totalHours'] as num?)?.toDouble() ?? 0.0,
      onHours: (json['onHours'] as num?)?.toDouble() ?? 0.0,
      offHours: (json['offHours'] as num?)?.toDouble() ?? 0.0,
      timelinePoints: points,
    );
  }
}

class DeviceCommand {
  const DeviceCommand({
    this.isOn,
    this.brightness,
    this.temperature,
    this.r,
    this.g,
    this.b,
    this.isAc = false,
    this.acAction,
    this.mode,
    this.fan,
    this.swing,
    this.hour,
    this.halfHour,
    this.cancelTimer,
    this.customAction,
    this.customParams,
    this.gateAction,
  });

  final bool? isOn;
  final int? brightness;
  final int? temperature;

  // LED RGB
  final int? r;
  final int? g;
  final int? b;

  // Air Conditioner
  final bool isAc;
  final String? acAction;
  final String? mode;
  final String? fan;
  final bool? swing;
  final int? hour;
  final bool? halfHour;
  final bool? cancelTimer;
  final String? customAction;
  final Map<String, dynamic>? customParams;

  // Gate / Door (Cổng / Cửa cuốn)
  final String? gateAction;
}
