import 'package:flutter_test/flutter_test.dart';
import 'package:syna/features/camera_ai/domain/perception_models.dart';

void main() {
  test('camera actions parse toggle state and notifications', () {
    final cam = AiCamera.fromJson({
      'key': 'front_door',
      'mode': 'door',
      'actions': [
        {
          'key': 'd',
          'label': 'Độ sâu / hồng ngoại',
          'toggle': true,
          'on': false,
        },
        {
          'key': 'u',
          'label': 'Thông báo người lạ',
          'toggle': true,
          'on': true,
          'offline': true,
        },
      ],
    });
    expect(cam.actions.map((a) => a.toggle), [true, true]);
    expect(cam.actions.map((a) => a.on), [false, true]);
    expect(cam.actions.last.offline, isTrue);

    final res = PerceptionNotifications.fromJson({
      'now': 1700000010.5,
      'items': [
        {
          'id': 'door-1700000009.0',
          'kind': 'UNKNOWN_PERSON',
          'title': 'Người lạ trước cửa chính',
          'message': 'Camera cửa chính phát hiện người lạ',
          'time': 1700000009.0,
        },
      ],
    });
    expect(res.now, 1700000010.5);
    expect(res.items.single.kind, 'UNKNOWN_PERSON');
  });

  test('camera list parses status, source and options', () {
    final list = AiCameraList.fromJson({
      'realsense': true,
      'cameras': [
        {
          'key': 'kid_room',
          'name': 'Camera phòng con',
          'mode': 'study',
          'purpose': 'Khuôn mặt → đếm giờ học của con',
          'sourceLabel': 'RealSense D455',
          'running': true,
          'startedAt': 1700000000.5,
          'sharedWithRunning': ['front_door'],
          'options': {'child': 'Bin'},
        },
        {
          'key': 'garage',
          'name': 'Camera Garage',
          'mode': 'garage',
          'running': false,
          'lastExit': {'code': 1, 'at': 1},
        },
      ],
      'enroll': {'key': 'enroll', 'running': false},
    });
    expect(list.realsense, isTrue);
    expect(list.cameras.first.options['child'], 'Bin');
    expect(list.cameras.first.sharedWithRunning, ['front_door']);
    expect(list.cameras.first.startedAt, isNotNull);
    expect(list.cameras.last.crashed, isTrue);
    expect(list.enroll.running, isFalse);
  });

  test('study overview parses children, running session and history', () {
    final data = StudyOverview.fromJson({
      'ratio': {'studyMinutes': 2, 'playMinutes': 1},
      'pinRequired': true,
      'camera': {'key': 'kid_room', 'running': false},
      'children': [
        {
          'id': 'bin',
          'name': 'Bin',
          'todaySeconds': 600,
          'totalSeconds': 1200.5,
          'availableSeconds': 600,
          'rewardSeconds': 0,
          'week': [
            {'day': '2026-11-24', 'seconds': 600},
          ],
          'running': {
            'id': 's1',
            'device': 'tv',
            'deviceName': 'TV',
            'seconds': 300,
            'status': 'running',
            'remainingSeconds': 120,
            'end': 1700000300,
          },
          'history': [
            {
              'type': 'convert',
              'at': 1700000000,
              'studySeconds': 600,
              'rewardSeconds': 300,
              'studyMinutes': 2,
              'playMinutes': 1,
            },
            {
              'type': 'session',
              'at': 1700000000,
              'id': 's0',
              'device': 'computer',
              'deviceName': 'Máy tính',
              'seconds': 60,
              'status': 'done',
              'offOk': false,
              'offMessage': 'Máy tính chưa cấu hình id thiết bị',
            },
          ],
        },
      ],
    });
    final child = data.children.single;
    expect(data.pinRequired, isTrue);
    expect(data.studyMinutes, 2);
    expect(child.running!.isRunning, isTrue);
    expect(child.week.single.seconds, 600);
    expect(child.history.first.isConversion, isTrue);
    expect(child.history.last.session!.offOk, isFalse);
  });

  test('monitor status: empty live means camera not running', () {
    final status = MonitorStatus.fromJson({
      'mode': 'Giám sát con chơi game, xem TV',
      'settings': {
        'active': true,
        'since': 1700000000,
        'alert_minutes': 60,
        'computer_alert_minutes': 30,
        'repeat_minutes': 10,
      },
      'live': <String, dynamic>{},
    });
    expect(status.settings.active, isTrue);
    expect(status.settings.computerMinutes, 30);
    expect(status.live.available, isFalse);

    final alert = MonitorAlert.fromJson({
      'device': 'computer',
      'actions': ['POWER_OFF'],
      'threshold_minutes': 30,
      'watched_seconds': 1800,
      'message': 'Có người đang ngồi chơi máy tính liên tục 30:00',
    });
    expect(alert.isComputer && alert.canPowerOff, isTrue);
  });

  test('garage verdicts and duration formatting', () {
    final g = GarageOverview.fromJson({
      'antiSpoof': false,
      'plates': [
        {'plate': '30A12345', 'display': '30A-123.45', 'owner': 'Bố'},
      ],
      'events': [
        {'display': '51G-678.90', 'verdict': 'UNKNOWN', 'time': 1},
        {'display': '30A-123.45', 'verdict': 'OPENED', 'time': 2},
      ],
      'camera': {'key': 'garage'},
    });
    expect(g.plates.single.display, '30A-123.45');
    expect(g.events.map((e) => e.verdict), [
      PlateVerdict.unknown,
      PlateVerdict.opened,
    ]);
    expect(formatDuration(125), '02:05');
    expect(formatDuration(3725), '1:02:05');
    expect(formatMinutesText(5400), '1 giờ 30 phút');
    expect(formatMinutesText(20), '20 giây');
  });
}
