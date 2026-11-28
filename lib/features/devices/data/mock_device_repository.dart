import 'dart:io';

import '../domain/device.dart';
import '../domain/device_repository.dart';

class MockDeviceRepository implements DeviceRepository {
  final List<Device> _devices = [
    const Device(
      id: 'living-lamp',
      name: 'Living Room Lamp',
      roomId: 'living-room',
      type: DeviceType.light,
      status: DeviceStatus.online,
      isOn: true,
      brightness: 80,
      energyWatts: 9.4,
      subtitle: '80% Brightness',
      isFavorite: true,
      switchCycles: 3820,
      maxRatedCycles: 100000,
      healthPercent: 96.18,
      uptimePercent: 99.4,
      manualOverrideActive: true,
    ),
    const Device(
      id: 'living-ceiling',
      name: 'Ceiling Light',
      roomId: 'living-room',
      type: DeviceType.light,
      status: DeviceStatus.online,
      isOn: true,
      brightness: 100,
      energyWatts: 14.5,
      subtitle: '100% Brightness',
    ),
    const Device(
      id: 'living-led-rgb',
      name: 'Smart LED RGB Strip',
      roomId: 'living-room',
      type: DeviceType.ledRgb,
      status: DeviceStatus.online,
      isOn: true,
      brightness: 80,
      r: 76,
      g: 158,
      b: 255,
      energyWatts: 16.5,
      subtitle: 'Color: Neon Blue',
      isFavorite: true,
    ),
    const Device(
      id: 'living-ac',
      name: 'Air Conditioner',
      roomId: 'living-room',
      type: DeviceType.thermostat,
      status: DeviceStatus.online,
      isOn: true,
      temperature: 24,
      acMode: 'COOL',
      acFan: 'AUTO',
      acSwing: true,
      timerEnabled: false,
      timerHour: 0,
      timerHalfHour: false,
      energyWatts: 720,
      subtitle: 'Cooling • 24°C',
    ),
    const Device(
      id: 'living-fan',
      name: 'Ceiling Fan',
      roomId: 'living-room',
      type: DeviceType.fan,
      status: DeviceStatus.online,

      isOn: false,
      energyWatts: 0,
      subtitle: 'Off',
    ),
    const Device(
      id: 'living-tv',
      name: 'Smart TV',
      roomId: 'living-room',
      type: DeviceType.tv,
      status: DeviceStatus.online,
      isOn: false,
      energyWatts: 95,
      subtitle: 'Living room • 55"',
      isFavorite: true,
      rawType: 'SMART_TV',
    ),
    const Device(
      id: 'living-motion',
      name: 'Motion Sensor',
      roomId: 'living-room',
      type: DeviceType.sensor,
      status: DeviceStatus.online,
      isOn: true,
      energyWatts: 0.4,
      subtitle: 'No motion',
    ),
    const Device(
      id: 'living-dht22',
      name: 'DHT22 Sensor',
      roomId: 'living-room',
      type: DeviceType.sensor,
      rawType: 'TEMP_HUMID_SENSOR',
      status: DeviceStatus.online,
      isOn: true,
      temperature: 26,
      humidity: 68,
      energyWatts: 0.1,
      subtitle: '26°C - 68%',
    ),
    const Device(
      id: 'kitchen-gas',
      name: 'Gas Sensor MQ-135',
      roomId: 'kitchen',
      type: DeviceType.sensor,
      rawType: 'GAS_SENSOR',
      status: DeviceStatus.online,
      isOn: true,
      energyWatts: 0.8,
      subtitle: 'Không khí sạch',
    ),
    const Device(
      id: 'entry-door-sensor',
      name: 'Door Sensor',
      roomId: 'entry',
      type: DeviceType.sensor,
      rawType: 'DOOR_SENSOR',
      status: DeviceStatus.online,
      isOn: true,
      gateState: 'CLOSED',
      energyWatts: 0.1,
      subtitle: 'Cửa đang đóng',
    ),
    const Device(
      id: 'living-energy-meter',
      name: 'Energy Meter',
      roomId: 'living-room',
      type: DeviceType.sensor,
      rawType: 'ENERGY_METER',
      status: DeviceStatus.online,
      isOn: true,
      energyWatts: 1250,
      subtitle: 'Tổng công suất',
    ),
    const Device(
      id: 'bedroom-ac',
      name: 'Bedroom AC',
      roomId: 'bedroom',
      type: DeviceType.thermostat,
      status: DeviceStatus.online,
      isOn: true,
      temperature: 20,
      energyWatts: 680,
      subtitle: 'Cooling to 20°C',
      isFavorite: true,
    ),
    const Device(
      id: 'main-lock',
      name: 'Main Entrance',
      roomId: 'entry',
      type: DeviceType.lock,
      status: DeviceStatus.online,
      isOn: true,
      energyWatts: 1.2,
      subtitle: 'Secured',
      isFavorite: true,
    ),
    const Device(
      id: 'kitchen-speaker',
      name: 'Kitchen Speaker',
      roomId: 'kitchen',
      type: DeviceType.speaker,
      status: DeviceStatus.online,
      isOn: true,
      brightness: 45,
      energyWatts: 12,
      subtitle: 'Morning Jazz Playlist',
      isFavorite: true,
    ),
    const Device(
      id: 'patio-camera',
      name: 'Patio Camera',
      roomId: 'patio',
      type: DeviceType.camera,
      status: DeviceStatus.online,
      isOn: true,
      energyWatts: 6.8,
      subtitle: 'Live',
    ),
    const Device(
      id: 'office-fan',
      name: 'Office Fan',
      roomId: 'office',
      type: DeviceType.fan,
      status: DeviceStatus.offline,
      isOn: false,
      energyWatts: 0,
      subtitle: 'Offline',
    ),
    const Device(
      id: 'garage-door',
      name: 'Garage Door',
      roomId: 'garage',
      type: DeviceType.lock,
      status: DeviceStatus.online,
      isOn: false,
      energyWatts: 0.8,
      subtitle: 'Secured',
      isFavorite: true,
    ),
    const Device(
      id: 'bathroom-light',
      name: 'Bathroom Light',
      roomId: 'bathroom',
      type: DeviceType.light,
      status: DeviceStatus.online,
      isOn: true,
      brightness: 70,
      energyWatts: 7.2,
      subtitle: '70% Brightness',
    ),
    const Device(
      id: 'garden-sprinkler',
      name: 'Sprinklers',
      roomId: 'garden',
      type: DeviceType.sensor,
      status: DeviceStatus.online,
      isOn: true,
      energyWatts: 25.0,
      subtitle: 'Watering Active',
    ),
    const Device(
      id: 'garden-water-pump',
      name: 'Water Pump',
      roomId: 'garden',
      type: DeviceType.waterPump,
      rawType: 'WATER_PUMP',
      status: DeviceStatus.online,
      isOn: false,
      energyWatts: 35.0,
      subtitle: 'Garden Water Pump',
      isFavorite: true,
    ),
  ];

  @override
  Future<List<Device>> getDevices() async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    final now = DateTime.now();
    return _devices.map((d) {
      if (d.manualOverrideActive == true &&
          (d.manualOverrideUntil == null || d.manualOverrideUntil!.isEmpty)) {
        return d.copyWith(
          manualOverrideUntil: now
              .add(const Duration(minutes: 28, seconds: 30))
              .toIso8601String(),
        );
      }
      return d;
    }).toList();
  }

  @override
  Future<Device> getDeviceById(String id) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    final device = _devices.firstWhere((device) => device.id == id);
    if (device.manualOverrideActive == true &&
        (device.manualOverrideUntil == null ||
            device.manualOverrideUntil!.isEmpty)) {
      return device.copyWith(
        manualOverrideUntil: DateTime.now()
            .add(const Duration(minutes: 28, seconds: 30))
            .toIso8601String(),
      );
    }
    return device;
  }

  @override
  Future<Device> updateDeviceState(String id, DeviceCommand command) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final index = _devices.indexWhere((device) => device.id == id);
    if (index == -1) {
      throw StateError('Device not found: $id');
    }
    final current = _devices[index];

    int? nextTemp = command.temperature ?? current.temperature;
    if (command.acAction == 'TEMPERATURE_PLUS') {
      nextTemp = ((current.temperature ?? 24) + 1).clamp(20, 30);
    } else if (command.acAction == 'TEMPERATURE_MINUS') {
      nextTemp = ((current.temperature ?? 24) - 1).clamp(20, 30);
    }

    final updated = current.copyWith(
      isOn: command.isOn,
      brightness: command.brightness,
      temperature: nextTemp,
      r: command.r,
      g: command.g,
      b: command.b,
      acMode: command.mode,
      acFan: command.fan,
      acSwing: command.swing,
      timerEnabled: command.cancelTimer == true
          ? false
          : (command.hour != null ? true : null),
      timerHour: command.cancelTimer == true ? 0 : command.hour,
      timerHalfHour: command.cancelTimer == true ? false : command.halfHour,
    );
    _devices[index] = updated;
    return updated;
  }

  @override
  Future<Device> updateDeviceConfig(
    String id, {
    String? name,
    String? roomId,
    String? icon,
    double? wattage,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final index = _devices.indexWhere((d) => d.id == id);
    if (index == -1) {
      throw StateError('Device not found: $id');
    }
    final updated = _devices[index].copyWith(
      name: (name != null && name.trim().isNotEmpty) ? name.trim() : null,
      roomId: (roomId != null && roomId.isNotEmpty) ? roomId : null,
      energyWatts: wattage,
    );
    _devices[index] = updated;
    return updated;
  }

  @override
  Future<void> removeDevice(String id) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final index = _devices.indexWhere((d) => d.id == id);
    if (index == -1) {
      throw StateError('Device not found: $id');
    }
    _devices.removeAt(index);
  }

  @override
  Future<Device> cancelDeviceAutomation(String id, {int minutes = 30}) async {
    final index = _devices.indexWhere((d) => d.id == id);
    if (index == -1) {
      throw StateError('Device not found: $id');
    }
    final until = DateTime.now()
        .add(Duration(minutes: minutes))
        .toIso8601String();
    final updated = _devices[index].copyWith(
      manualOverrideUntil: until,
      manualOverrideActive: true,
    );
    _devices[index] = updated;
    return updated;
  }

  @override
  Future<Device> extendDeviceAutomation(String id, {int minutes = 60}) async {
    final index = _devices.indexWhere((d) => d.id == id);
    if (index == -1) {
      throw StateError('Device not found: $id');
    }
    final current = _devices[index];
    final currentDt = current.manualOverrideUntil != null
        ? DateTime.tryParse(current.manualOverrideUntil!)
        : null;
    final base = (currentDt != null && currentDt.isAfter(DateTime.now()))
        ? currentDt
        : DateTime.now();
    final until = base.add(Duration(minutes: minutes)).toIso8601String();
    final updated = current.copyWith(
      manualOverrideUntil: until,
      manualOverrideActive: true,
    );
    _devices[index] = updated;
    return updated;
  }

  @override
  Future<Device> resumeDeviceAutomation(String id) async {
    final index = _devices.indexWhere((d) => d.id == id);
    if (index == -1) {
      throw StateError('Device not found: $id');
    }
    final updated = _devices[index].copyWith(
      manualOverrideUntil: '',
      manualOverrideActive: false,
    );
    _devices[index] = updated;
    return updated;
  }

  @override
  Future<List<Map<String, dynamic>>> getDeviceOverrideHistory(String id) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final now = DateTime.now();
    return [
      {
        'action': 'CANCEL_AUTOMATION',
        'source': 'APP',
        'createdAt': now
            .subtract(const Duration(minutes: 12))
            .toIso8601String(),
        'expiresAt': now.add(const Duration(minutes: 18)).toIso8601String(),
        'durationMinutes': 30,
      },
      {
        'action': 'RESUME',
        'source': 'APP',
        'createdAt': now.subtract(const Duration(hours: 4)).toIso8601String(),
        'expiresAt': null,
        'durationMinutes': 0,
      },
    ];
  }

  @override
  Future<Device> getDeviceHealth(String id) async {
    final index = _devices.indexWhere((d) => d.id == id);
    if (index == -1) {
      throw StateError('Device not found: $id');
    }
    final updated = _devices[index].copyWith(
      switchCycles: 1450,
      maxRatedCycles: 100000,
      healthPercent: 98.55,
      uptimePercent: 99.4,
      chatteringWarning: false,
      safetyTripped: false,
    );
    _devices[index] = updated;
    return updated;
  }

  @override
  Future<DeviceUptimeInfo> getDeviceUptime(String id, {int days = 7}) async {
    await Future<void>.delayed(const Duration(milliseconds: 80));
    final points = List<UptimeTimelinePoint>.generate(24, (hour) {
      final isOnHour = (hour >= 6 && hour <= 9) || (hour >= 17 && hour <= 22);
      return UptimeTimelinePoint(
        hour: hour,
        state: isOnHour ? 'ON' : 'OFF',
        durationSeconds: isOnHour ? 3600 : 0,
      );
    });
    return DeviceUptimeInfo(
      uptimePercent: 99.4,
      totalHours: days * 24.0,
      onHours: days * 10.0,
      offHours: days * 14.0,
      timelinePoints: points,
    );
  }

  @override
  Future<List<Map<String, dynamic>>> getDeviceAuditHistory(String id) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final now = DateTime.now();
    return [
      {
        'id': 'hist-1',
        'source': 'APP',
        'changedAt': now.subtract(const Duration(minutes: 5)).toIso8601String(),
        'previousState': {'isOn': false, 'brightness': 0},
        'newState': {'isOn': true, 'brightness': 80},
      },
      {
        'id': 'hist-2',
        'source': 'MANUAL_OVERRIDE',
        'changedAt': now
            .subtract(const Duration(minutes: 32))
            .toIso8601String(),
        'previousState': {'manualOverride': false},
        'newState': {'manualOverride': true, 'durationMinutes': 30},
      },
      {
        'id': 'hist-3',
        'source': 'AUTOMATION',
        'changedAt': now.subtract(const Duration(hours: 3)).toIso8601String(),
        'previousState': {'isOn': true, 'brightness': 100},
        'newState': {'isOn': false, 'brightness': 0},
      },
      {
        'id': 'hist-4',
        'source': 'VOICE',
        'changedAt': now.subtract(const Duration(hours: 7)).toIso8601String(),
        'previousState': {'isOn': false},
        'newState': {'isOn': true, 'brightness': 100},
      },
    ];
  }

  @override
  Future<String> exportDeviceAuditExcel(String id, String deviceName) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final sanitized = deviceName.replaceAll(RegExp(r'\s+'), '_');
    try {
      final file = File('/sdcard/Download/lich_su_${sanitized}_$id.xlsx');
      await file.writeAsString('HESTA_SMART_HOME_EXCEL_AUDIT_REPORT');
      return file.path;
    } catch (_) {
      return 'lich_su_${sanitized}_$id.xlsx';
    }
  }

  @override
  Future<String> exportDeviceAuditCsv(String id, String deviceName) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final sanitized = deviceName.replaceAll(RegExp(r'\s+'), '_');
    try {
      final file = File('/sdcard/Download/lich_su_${sanitized}_$id.csv');
      await file.writeAsString('changedAt,source,previousState,newState\n');
      return file.path;
    } catch (_) {
      return 'lich_su_${sanitized}_$id.csv';
    }
  }

  @override
  Future<Device> updateDeviceWattage(String id, double wattage) async {
    return updateDeviceConfig(id, wattage: wattage);
  }

  @override
  Future<Device> setFavorite(String id, bool favorite) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    final index = _devices.indexWhere((d) => d.id == id);
    if (index == -1) throw StateError('Device not found: $id');
    final updated = _devices[index].copyWith(isFavorite: favorite);
    _devices[index] = updated;
    return updated;
  }
}
