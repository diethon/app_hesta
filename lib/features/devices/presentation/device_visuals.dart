import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../domain/device.dart';

/// Map thuần UI: DeviceType/id → icon, màu glow, ảnh sản phẩm.
/// Ảnh nào chưa có asset thật thì trả null (card sẽ fallback icon tile)
/// — danh sách còn thiếu ghi ở assets/ASSETS_NEEDED.md.
abstract final class DeviceVisuals {
  /// Icon theo thiết bị cụ thể (ổ cắm dùng icon nguồn thay vì loa).
  static IconData iconFor(Device d) =>
      isPlug(d) ? Icons.power_rounded : icon(d.type);

  static IconData icon(DeviceType type) => switch (type) {
    DeviceType.light => Icons.lightbulb_rounded,
    DeviceType.ledRgb => Icons.palette_rounded,
    DeviceType.thermostat => Icons.ac_unit_rounded,
    DeviceType.lock => Icons.lock_rounded,
    DeviceType.speaker => Icons.speaker_rounded,
    DeviceType.camera => Icons.videocam_rounded,
    DeviceType.fan => Icons.air_rounded,
    DeviceType.sensor => Icons.sensors_rounded,
    DeviceType.waterPump => Icons.water_drop_rounded,
    DeviceType.tv => Icons.tv_rounded,
    DeviceType.computer => Icons.computer_rounded,
  };

  /// Màu accent/glow theo loại thiết bị. Thiết bị "phát sáng / năng lượng"
  /// dùng cam thương hiệu; còn lại dùng tông trung tính có sắc nhẹ.
  static Color accent(DeviceType type, Brightness brightness) {
    return switch (type) {
      DeviceType.light => AppColors.lightGlow,
      DeviceType.ledRgb => AppColors.orbViolet,
      DeviceType.thermostat => AppColors.orbAzure,
      DeviceType.lock => AppColors.auroraMintOnLight,
      DeviceType.speaker => AppColors.orbViolet,
      DeviceType.camera => AppColors.orbAzure,
      DeviceType.fan => AppColors.orbTeal,
      DeviceType.waterPump => AppColors.orbTeal,
      DeviceType.sensor => AppColors.auroraMintOnLight,
      DeviceType.tv => AppColors.orbAzure,
      // Tím như đèn RGB trong thùng máy của model 3D.
      DeviceType.computer => AppColors.orbViolet,
    };
  }

  // ─────────────────────────────────────────────────────────────────
  // Mô hình 3D (GLB) cho từng thiết bị / cảm biến
  // ─────────────────────────────────────────────────────────────────

  static const _models = 'assets/models/devices';

  static bool _nameHas(Device d, List<String> keys) {
    final hay =
        '${_stripDiacritics(d.name)} ${d.id.toLowerCase()} '
        '${(d.rawType ?? '').toLowerCase()}';
    return keys.any(hay.contains);
  }

  static bool _isCurtain(Device d) => _nameHas(d, const ['curtain', 'rem ']);

  /// Ổ cắm thông minh. Backend gộp SOCKET / SMART_PLUG vào
  /// [DeviceType.speaker] nên phải nhận diện qua rawType / tên.
  static bool isPlug(Device d) {
    if (d.type != DeviceType.speaker) return false;
    final raw = (d.rawType ?? '').toUpperCase();
    if (raw.contains('SOCKET') || raw.contains('PLUG')) return true;
    return _nameHas(d, const ['plug', 'socket', 'outlet', 'o cam']);
  }

  /// Loại cảm biến suy ra từ rawType / tên / id (DHT22, PIR, MQ-135…).
  static SensorKind sensorKind(Device d) {
    if (_nameHas(d, const ['flame', 'fire', 'lua', 'chay'])) {
      return SensorKind.flame;
    }
    if (_nameHas(d, const ['gas', 'smoke', 'mq-', 'mq1', 'khoi', 'khi '])) {
      return SensorKind.gas;
    }
    if (_nameHas(d, const ['radar', 'mmwave', 'presence', 'fall', 'te nga'])) {
      return SensorKind.radar;
    }
    if (_nameHas(d, const ['motion', 'pir', 'chuyen dong'])) {
      return SensorKind.motion;
    }
    if (_nameHas(d, const ['door', 'contact', 'magnet', 'cua', 'window'])) {
      return SensorKind.door;
    }
    if (_nameHas(d, const ['energy', 'power', 'pzem', 'meter', 'dien nang'])) {
      return SensorKind.energy;
    }
    if (_nameHas(d, const ['lux', 'light', 'bh1750', 'anh sang', 'ldr'])) {
      return SensorKind.light;
    }
    return SensorKind.tempHumidity;
  }

  /// Model 3D cho thiết bị; null nếu loại này chưa có model.
  static DeviceModelSpec? model(Device d) {
    if (_isCurtain(d)) {
      return const DeviceModelSpec(
        src: '$_models/Curtain.glb',
        kind: DeviceModelKind.curtain,
        cameraOrbit: '-18deg 82deg auto',
      );
    }
    // Chỉ cửa cuốn / cổng dùng model cửa cuốn; cửa ra vào (DOOR) dùng khoá cửa.
    if (d.isRollingDoor) {
      return const DeviceModelSpec(
        src: '$_models/RollerShutter.glb',
        kind: DeviceModelKind.shutter,
        cameraOrbit: '-20deg 82deg auto',
      );
    }
    if (isPlug(d)) {
      return const DeviceModelSpec(
        src: '$_models/SmartPlug.glb',
        kind: DeviceModelKind.plug,
        // Mặt ổ cắm hướng +Z, nút nguồn ở đỉnh → nhìn chéo, hơi từ trên.
        cameraOrbit: '-28deg 74deg auto',
      );
    }
    return switch (d.type) {
      // Mọi thiết bị LIGHT dùng đèn thả công nghiệp; camera nhắm vào chao
      // đèn (dây treo dài 0.8 m chạy ra mép trên khung hình).
      DeviceType.light => const DeviceModelSpec(
        src: '$_models/PendantIndustrial.glb',
        kind: DeviceModelKind.lamp,
        // Nhìn hơi từ dưới lên để thấy mặt kính phát sáng.
        cameraOrbit: '-20deg 108deg 0.95m',
        cameraTarget: '0m -1.05m 0m',
        fieldOfView: '30deg',
      ),
      DeviceType.ledRgb => const DeviceModelSpec(
        src: '$_models/RGBLamp.glb',
        kind: DeviceModelKind.rgb,
        cameraOrbit: '-20deg 76deg auto',
      ),
      DeviceType.thermostat => const DeviceModelSpec(
        src: '$_models/AirConditioner.glb',
        kind: DeviceModelKind.ac,
        cameraOrbit: '-24deg 84deg auto',
      ),
      DeviceType.fan => const DeviceModelSpec(
        src: '$_models/Fan.glb',
        kind: DeviceModelKind.fan,
        cameraOrbit: '-22deg 80deg auto',
      ),
      DeviceType.lock => const DeviceModelSpec(
        src: '$_models/SmartLock.glb',
        kind: DeviceModelKind.lock,
        cameraOrbit: '-24deg 86deg auto',
      ),
      DeviceType.waterPump => const DeviceModelSpec(
        src: '$_models/WaterPump.glb',
        kind: DeviceModelKind.pump,
        cameraOrbit: '-32deg 70deg auto',
      ),
      DeviceType.tv => const DeviceModelSpec(
        src: '$_models/SmartTV.glb',
        kind: DeviceModelKind.tv,
        cameraOrbit: '-18deg 84deg auto',
      ),
      // Màn hình + bàn phím phía trước, thùng máy kính cường lực bên cạnh →
      // nhìn chéo, hơi từ trên để thấy cả quạt RGB trong thùng.
      DeviceType.computer => const DeviceModelSpec(
        src: '$_models/Computer.glb',
        kind: DeviceModelKind.computer,
        cameraOrbit: '-28deg 76deg auto',
      ),
      DeviceType.sensor => switch (sensorKind(d)) {
        SensorKind.tempHumidity => const DeviceModelSpec(
          src: '$_models/TempHumiditySensor.glb',
          kind: DeviceModelKind.sensorTh,
          cameraOrbit: '-24deg 82deg auto',
        ),
        SensorKind.motion => const DeviceModelSpec(
          src: '$_models/MotionSensor.glb',
          kind: DeviceModelKind.sensorMotion,
          cameraOrbit: '-26deg 82deg auto',
        ),
        SensorKind.gas => const DeviceModelSpec(
          src: '$_models/GasSensor.glb',
          kind: DeviceModelKind.sensorGas,
          // Gắn trần → nhìn từ dưới lên.
          cameraOrbit: '-20deg 118deg auto',
        ),
        SensorKind.door => const DeviceModelSpec(
          src: '$_models/DoorSensor.glb',
          kind: DeviceModelKind.sensorDoor,
          cameraOrbit: '-30deg 76deg auto',
        ),
        SensorKind.radar => const DeviceModelSpec(
          src: '$_models/RadarSensor.glb',
          kind: DeviceModelKind.sensorRadar,
          cameraOrbit: '-26deg 82deg auto',
        ),
        SensorKind.energy => const DeviceModelSpec(
          src: '$_models/EnergyMeter.glb',
          kind: DeviceModelKind.sensorEnergy,
          // Dây điện dài 1 m → nhắm camera vào thân công tơ + kẹp CT.
          cameraOrbit: '-24deg 82deg 0.45m',
          cameraTarget: '0.03m -0.035m 0.02m',
          fieldOfView: '30deg',
        ),
        SensorKind.light => const DeviceModelSpec(
          src: '$_models/LightSensor.glb',
          kind: DeviceModelKind.sensorLight,
          cameraOrbit: '-25deg 70deg auto',
        ),
        SensorKind.flame => const DeviceModelSpec(
          src: '$_models/FlameSensor.glb',
          kind: DeviceModelKind.sensorFlame,
          cameraOrbit: '-30deg 76deg auto',
        ),
      },
      _ => null,
    };
  }

  /// Ảnh sản phẩm PNG (nền trong) cho grid card trong phòng.
  static String? productImage(Device device) {
    const byId = <String, String>{
      'living-ceiling':
          'assets/images/room_devices/livingroom_devices/celling light.png',
      'living-lamp':
          'assets/images/room_devices/livingroom_devices/pendant light.png',
      'living-led-rgb':
          'assets/images/room_devices/bedroom_devices/led rgb.png',
      'living-ac':
          'assets/images/room_devices/bedroom_devices/Air conditioner.png',
      'bedroom-ac':
          'assets/images/room_devices/bedroom_devices/Air conditioner.png',
      'garage-door':
          'assets/images/room_devices/garage_devices/siding gate.png',
      'main-lock': 'assets/images/room_devices/garage_devices/siding gate.png',
      'living-fan': 'assets/images/room_devices/livingroom_devices/fan.png',
    };

    final exact = byId[device.id];
    if (exact != null) return exact;

    final idLower = device.id.toLowerCase();
    final nameLower = device.name.toLowerCase();

    // Nhận diện theo tên / ID cổng trượt hoặc cửa
    if (idLower.contains('gate') ||
        nameLower.contains('gate') ||
        idLower.contains('siding') ||
        nameLower.contains('siding') ||
        idLower.contains('sliding') ||
        nameLower.contains('sliding') ||
        nameLower.contains('cổng') ||
        nameLower.contains('cong')) {
      return 'assets/images/room_devices/garage_devices/siding gate.png';
    }

    // Nhận diện điều hoà
    // Không so 'ac' trong id: id là UUID hex nên hầu như thiết bị nào cũng khớp.
    if (device.type == DeviceType.thermostat ||
        nameLower.contains('conditioner') ||
        nameLower.contains('điều hòa') ||
        nameLower.contains('dieu hoa')) {
      return 'assets/images/room_devices/bedroom_devices/Air conditioner.png';
    }

    // Nhận diện LED RGB
    if (device.type == DeviceType.ledRgb ||
        idLower.contains('rgb') ||
        nameLower.contains('rgb')) {
      return 'assets/images/room_devices/bedroom_devices/led rgb.png';
    }

    // Ảnh cổng trượt chỉ hợp với cổng; cửa / cửa cuốn / rèm dùng icon.
    if (device.type == DeviceType.lock &&
        !(device.rawType ?? '').toUpperCase().contains('GATE')) {
      return null;
    }
    return _typeProductImage(device.type);
  }

  static String? _typeProductImage(DeviceType type) => switch (type) {
    DeviceType.light =>
      'assets/images/room_devices/livingroom_devices/pendant light.png',
    DeviceType.ledRgb =>
      'assets/images/room_devices/bedroom_devices/led rgb.png',
    DeviceType.thermostat =>
      'assets/images/room_devices/bedroom_devices/Air conditioner.png',
    DeviceType.fan => 'assets/images/room_devices/livingroom_devices/fan.png',
    DeviceType.lock =>
      'assets/images/room_devices/garage_devices/siding gate.png',
    _ => null,
  };

  static const _backgrounds = 'assets/images/backgrounds';

  /// Ảnh nền full-bleed (sẽ được làm mờ) cho màn device detail.
  /// null → giữ nền chung của app (AmbientBackground).
  static String? detailImage(Device device) {
    // Thứ tự giống [model]: rèm → cổng/cửa cuốn → theo DeviceType.
    if (_isCurtain(device)) return '$_backgrounds/curtain.jpg';
    if (device.isRollingDoor || _nameHas(device, const ['sliding', 'siding'])) {
      return '$_backgrounds/Rolling door.jpg';
    }
    if (device.isDoor) return '$_backgrounds/door.jpg';
    if (isPlug(device)) return '$_backgrounds/Smart Plug.jpg';

    return switch (device.type) {
      DeviceType.light => '$_backgrounds/light.jpg',
      DeviceType.ledRgb => '$_backgrounds/led rgb.jpg',
      DeviceType.thermostat => '$_backgrounds/AC.jpg',
      DeviceType.fan => '$_backgrounds/fan.jpg',
      DeviceType.lock => '$_backgrounds/door.jpg',
      DeviceType.waterPump => '$_backgrounds/water pump.jpg',
      DeviceType.tv => '$_backgrounds/TV.jpg',
      DeviceType.computer => '$_backgrounds/pc.jpg',
      _ => null,
    };
  }

  /// Bỏ dấu tiếng Việt và chuẩn hoá về chữ thường không dấu.
  static String _stripDiacritics(String str) {
    const withDia =
        'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
    const withoutDia =
        'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
    var result = str.toLowerCase();
    for (int i = 0; i < withDia.length; i++) {
      result = result.replaceAll(withDia[i], withoutDia[i]);
    }
    return result;
  }

  /// Chuẩn hoá tên / slug / id phòng sang loại phòng chuẩn:
  /// 'living-room', 'bedroom', 'kitchen', 'garage', 'bathroom', 'garden'.
  /// Hỗ trợ cả tiếng Việt (có dấu / không dấu) và tiếng Anh:
  /// - Phòng khách / Living Room / phong-khach → 'living-room'
  /// - Phòng ngủ / Bedroom / phong-ngu → 'bedroom'
  /// - Phòng bếp / Nhà bếp / Bếp / Kitchen / phong-bep → 'kitchen'
  /// - Garage / Nhà xe / Gara → 'garage'
  /// - Phòng tắm / Nhà vệ sinh / Bathroom / WC → 'bathroom'
  /// - Sân vườn / Vườn / Garden / Ban công → 'garden'
  static String? canonicalRoomType(String? input) {
    if (input == null || input.trim().isEmpty) return null;
    final cleaned = input.trim().toLowerCase();

    // Khớp trực tiếp mã chuẩn
    switch (cleaned) {
      case 'living-room':
      case 'livingroom':
        return 'living-room';
      case 'bedroom':
        return 'bedroom';
      case 'kitchen':
        return 'kitchen';
      case 'garage':
        return 'garage';
      case 'bathroom':
        return 'bathroom';
      case 'garden':
        return 'garden';
    }

    final normalized = _stripDiacritics(cleaned);

    // Phòng khách / Living Room
    if (normalized.contains('khach') ||
        normalized.contains('living') ||
        normalized.contains('sinh hoat')) {
      return 'living-room';
    }

    // Phòng ngủ / Bedroom
    if (normalized.contains('ngu') || normalized.contains('bed')) {
      return 'bedroom';
    }

    // Bếp / Kitchen / Phòng ăn
    if (normalized.contains('bep') ||
        normalized.contains('kitchen') ||
        normalized.contains('dining') ||
        normalized.contains('nau an') ||
        normalized.contains('phong an') ||
        normalized.contains('nha an')) {
      return 'kitchen';
    }

    // Nhà vệ sinh / Phòng tắm / Bathroom
    if (normalized.contains('tam') ||
        normalized.contains('bath') ||
        normalized.contains('toilet') ||
        normalized.contains('wc') ||
        normalized.contains('ve sinh')) {
      return 'bathroom';
    }

    // Garage / Nhà xe / Bãi đỗ xe
    if (normalized.contains('garage') ||
        normalized.contains('gara') ||
        normalized.contains('nha xe') ||
        normalized.contains('bai xe') ||
        normalized.contains('do xe')) {
      return 'garage';
    }

    // Sân vườn / Garden / Ban công
    if (normalized.contains('vuon') ||
        normalized.contains('garden') ||
        normalized.contains('san') ||
        normalized.contains('balcony') ||
        normalized.contains('ban cong')) {
      return 'garden';
    }

    return null;
  }

  /// Ảnh nền phòng full-bleed (dọc) cho màn room device.
  static String? roomBackground(String roomIdOrName) {
    final type = canonicalRoomType(roomIdOrName);
    return switch (type) {
      'living-room' => 'assets/images/rooms/vertical_room/livingroom.png',
      'bedroom' => 'assets/images/rooms/vertical_room/bedroom.jpg',
      'kitchen' => 'assets/images/rooms/vertical_room/kitchen.jpg',
      'garage' => 'assets/images/rooms/vertical_room/garage.jpg',
      'bathroom' => 'assets/images/rooms/vertical_room/bathroom.jpg',
      'garden' => 'assets/images/rooms/vertical_room/garden.jpg',
      _ => null,
    };
  }

  /// Ảnh (ngang) cho card phòng ở màn Rooms overview.
  static String? roomCardImage(String roomIdOrName) {
    final type = canonicalRoomType(roomIdOrName);
    return switch (type) {
      'living-room' => 'assets/images/rooms/horizontal_room/livingroom.jpg',
      'bedroom' => 'assets/images/rooms/horizontal_room/bedroom.jpg',
      'kitchen' => 'assets/images/rooms/horizontal_room/kitchen.jpg',
      'garage' => 'assets/images/rooms/horizontal_room/garage.jpg',
      'bathroom' => 'assets/images/rooms/horizontal_room/bathroom.jpg',
      'garden' => 'assets/images/rooms/horizontal_room/garden.jpg',
      _ => null,
    };
  }
}

/// Loại cảm biến (quyết định model 3D).
enum SensorKind { tempHumidity, motion, gas, door, radar, energy, light, flame }

/// Nhóm hành vi của model 3D — quyết định clip animation / vật liệu phát
/// sáng nào được điều khiển theo trạng thái thiết bị.
enum DeviceModelKind {
  lamp,
  rgb,
  ac,
  fan,
  lock,
  shutter,
  curtain,
  pump,
  tv,
  computer,
  plug,
  sensorTh,
  sensorMotion,
  sensorGas,
  sensorDoor,
  sensorRadar,
  sensorEnergy,
  sensorLight,
  sensorFlame,
}

/// Mô tả một model GLB (thẻ lưới + màn chi tiết).
class DeviceModelSpec {
  const DeviceModelSpec({
    required this.src,
    required this.kind,
    this.cameraOrbit = '-20deg 80deg auto',
    this.cameraTarget,
    this.fieldOfView,
  });

  final String src;
  final DeviceModelKind kind;
  final String cameraOrbit;

  /// Điểm camera nhìn vào (toạ độ model); null → tâm bounding box.
  final String? cameraTarget;

  /// Góc nhìn camera; null → model-viewer tự tính.
  final String? fieldOfView;

  bool get isSensor => kind.name.startsWith('sensor');
}
