import 'package:flutter/material.dart';

/// The same product illustrations used by HESTA's web dashboard.
class DeviceArtwork extends StatelessWidget {
  const DeviceArtwork({
    required this.deviceType,
    this.name,
    this.isOn,
    this.isOnline,
    this.gateState,
    this.size = 56,
    this.fallbackIcon = Icons.devices_other_outlined,
    super.key,
  });

  final String? deviceType;
  final String? name;
  final bool? isOn;
  final bool? isOnline;
  final String? gateState;
  final double size;
  final IconData fallbackIcon;

  String? _artwork() {
    final type = deviceType?.trim().toUpperCase();
    final base = switch (type) {
      'LED_RGB' || 'LEDRGB' => 'led-rgb',
      'LED' || 'LIGHT' => 'light',
      'AIR_CONDITIONER' || 'AC' || 'AC_REMOTE' || 'THERMOSTAT' => 'ac',
      'TV' || 'SMART_TV' => 'tv',
      'FAN' || 'SMART_FAN' => 'fan',
      'WATER_PUMP' || 'WATERPUMP' || 'PUMP' => 'pump',
      'CAMERA_AI' || 'CAMERA' => 'camera',
      'GATE' || 'GATE_MOTOR' => 'gate',
      'ROLLING_DOOR' || 'SHUTTER' => 'rolling-door',
      'DOOR' || 'MAIN_DOOR' => 'door',
      'CURTAIN' => 'curtain',
      'LOCK' || 'SMART_LOCK' => 'lock',
      'SOCKET' || 'SMART_PLUG' || 'PLUG' => 'plug',
      'SWITCH' || 'RELAY' => 'switch',
      'IR_REMOTE' => 'ir-remote',
      'TEMP_HUMID_SENSOR' || 'TEMPERATURE_SENSOR' => 'sensor-temp',
      'LUX_SENSOR' || 'LIGHT_SENSOR' => 'sensor-lux',
      'SMOKE_SENSOR' => 'sensor-smoke',
      'FLAME_SENSOR' || 'FIRE_SENSOR' => 'sensor-flame',
      'GAS_SENSOR' => 'sensor-gas',
      'MOTION_SENSOR' => 'sensor-motion',
      _ => _artworkFromName(),
    };

    if (isOnline != true) return base;
    final state = gateState?.trim().toUpperCase();
    return switch ((base, state)) {
      ('door', 'OPEN' || 'OPENING' || 'STOPPED' || 'STOP') => 'door-open',
      ('curtain', 'CLOSED' || 'CLOSING' || 'CLOSE') => 'curtain-closed',
      ('rolling-door', 'OPEN' || 'OPENING' || 'STOPPED' || 'STOP') =>
        'rolling-door-open',
      ('tv', _) when isOn == true => 'tv-on',
      _ => base,
    };
  }

  String? _artworkFromName() {
    final label = name?.toLowerCase() ?? '';
    if (label.contains('cửa cuốn')) return 'rolling-door';
    if (label.contains('cửa chính') || label.contains('cửa ra vào')) {
      return 'door';
    }
    if (label.contains('rèm')) return 'curtain';
    if (label.contains('hồng ngoại')) return 'ir-remote';
    if (label.contains('khói')) return 'sensor-smoke';
    if (label.contains('khí gas') || label.contains('rò gas')) {
      return 'sensor-gas';
    }
    if (label.contains('chuyển động')) return 'sensor-motion';
    if (label.contains('điều hòa') || label.contains('máy lạnh')) return 'ac';
    if (label.contains('tivi') || label.contains('smart tv')) return 'tv';
    if (label.contains('quạt')) return 'fan';
    if (label.contains('ổ cắm')) return 'plug';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final artwork = _artwork();
    final type = deviceType?.trim().toUpperCase();
    final fallback = Icon(
      switch (type) {
        'REFRIGERATOR' => Icons.kitchen_outlined,
        'WATER_HEATER' => Icons.water_drop_outlined,
        'PC' || 'COMPUTER' => Icons.computer_outlined,
        _ => fallbackIcon,
      },
      size: size * 0.48,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return SizedBox.square(
      dimension: size,
      child: artwork == null
          ? Center(child: fallback)
          : ClipRRect(
              borderRadius: BorderRadius.circular(size * 0.20),
              child: Opacity(
                opacity: isOnline == false ? 0.58 : 1,
                child: Image.asset(
                  'assets/images/devices/$artwork.png',
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                  cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                      .ceil()
                      .clamp(1, 512)
                      .toInt(),
                  errorBuilder: (context, error, stackTrace) =>
                      Center(child: fallback),
                ),
              ),
            ),
    );
  }
}
