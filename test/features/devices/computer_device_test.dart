import 'package:flutter_test/flutter_test.dart';
import 'package:syna/features/automation/domain/rule_options.dart';
import 'package:syna/features/devices/data/models/device_dto.dart';
import 'package:syna/features/devices/domain/device.dart';
import 'package:syna/features/devices/presentation/device_visuals.dart';

void main() {
  group('COMPUTER (HestaSmartHomePcService)', () {
    Device parse(Map<String, dynamic> state, {String status = 'ONLINE'}) =>
        DeviceDto.fromJson({
          'id': '37427833-d754-4f6a-8d12-2595d1d4601d',
          'name': 'Máy tính của con',
          'roomId': 'bedroom',
          'deviceType': 'COMPUTER',
          'status': status,
          'currentState': state,
        }).toDomain();

    test('state từ agent (power ON + usage) → máy tính đang bật', () {
      final d = parse({
        'power': 'ON',
        'reason': 'USER_LOGON',
        'user': 'Bin',
        'usedMinutes': 35,
      });
      expect(d.type, DeviceType.computer);
      expect(d.isOn, isTrue);
      expect(d.canPowerOnRemotely, isFalse);
    });

    test('power OFF (tự tắt do giờ nghỉ) → đang tắt', () {
      expect(parse({'power': 'OFF', 'reason': 'CURFEW'}).isOn, isFalse);
    });

    test('dùng model 3D Computer.glb, kiểu computer', () {
      final spec = DeviceVisuals.model(parse({'power': 'ON'}));
      expect(spec?.src, 'assets/models/devices/Computer.glb');
      expect(spec?.kind, DeviceModelKind.computer);
    });

    test('automation chỉ cho phép tắt máy', () {
      final d = parse({'power': 'ON'});
      expect(deviceTypeCode(d), 'COMPUTER');
      final codes = deviceActions(d).map((o) => o.code).toSet();
      expect(codes, contains('TURN_OFF'));
      expect(codes, isNot(contains('TURN_ON')));
    });

    test('thiết bị khác vẫn bật được từ xa', () {
      final tv = DeviceDto.fromJson({
        'id': 'tv-1',
        'name': 'TV',
        'roomId': 'living',
        'deviceType': 'SMART_TV',
        'status': 'ONLINE',
        'currentState': {'power': 'OFF'},
      }).toDomain();
      expect(tv.canPowerOnRemotely, isTrue);
    });
  });
}
