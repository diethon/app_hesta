import 'package:flutter_test/flutter_test.dart';
import 'package:syna/features/devices/domain/device.dart';
import 'package:syna/features/devices/presentation/device_visuals.dart';

Device _lock(String rawType, {String name = 'Thiết bị', String id = 'dev-1'}) =>
    Device(
      id: id,
      name: name,
      roomId: 'r1',
      type: DeviceType.lock,
      status: DeviceStatus.online,
      isOn: true,
      rawType: rawType,
    );

void main() {
  test('DOOR là cửa ra vào, không phải cửa cuốn', () {
    final door = _lock('DOOR', name: 'Cửa chính');
    expect(door.isGate, isTrue); // vẫn điều khiển mở / đóng / dừng
    expect(door.isRollingDoor, isFalse);
    expect(door.isDoor, isTrue);
    expect(door.gateNoun, 'cửa');
    expect(DeviceVisuals.detailImage(door), endsWith('door.jpg'));
    expect(DeviceVisuals.detailImage(door), isNot(contains('Rolling')));
    expect(DeviceVisuals.model(door)!.src, endsWith('SmartLock.glb'));
  });

  test('ROLLING_DOOR và GATE là cửa cuốn / cổng', () {
    final rolling = _lock('ROLLING_DOOR', name: 'Cửa garage');
    expect(rolling.isRollingDoor, isTrue);
    expect(rolling.isDoor, isFalse);
    expect(rolling.gateNoun, 'cửa cuốn');
    expect(DeviceVisuals.detailImage(rolling), endsWith('Rolling door.jpg'));
    expect(DeviceVisuals.model(rolling)!.src, endsWith('RollerShutter.glb'));

    final gate = _lock('GATE', name: 'Cổng trước');
    expect(gate.isRollingDoor, isTrue);
    expect(gate.gateNoun, 'cổng');
  });

  test('rèm không phải cửa', () {
    final curtain = _lock('CURTAIN', name: 'Rèm phòng khách');
    expect(curtain.isRollingDoor, isFalse);
    expect(curtain.isDoor, isFalse);
    expect(curtain.gateNoun, 'rèm');
  });

  test('LED RGB có nền riêng', () {
    const led = Device(
      id: 'led-1',
      name: 'LED RGB',
      roomId: 'r1',
      type: DeviceType.ledRgb,
      status: DeviceStatus.online,
      isOn: true,
    );
    expect(DeviceVisuals.detailImage(led), endsWith('led rgb.jpg'));
  });
}
