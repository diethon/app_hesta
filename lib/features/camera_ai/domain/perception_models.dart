// Models của API perception service (smarthome-perception-service/app/api.py).

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;
int _i(Object? v) => (v as num?)?.toInt() ?? 0;
String _s(Object? v) => v?.toString() ?? '';
DateTime? _ts(Object? v) =>
    v is num ? DateTime.fromMillisecondsSinceEpoch((v * 1000).round()) : null;
List<Map<String, dynamic>> _list(Object? v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : const [];
Map<String, dynamic> _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : const {};

/// Một nút camera (phòng khách, garage, phòng con, cửa chính, giám sát).
class AiCamera {
  const AiCamera({
    required this.key,
    required this.name,
    required this.mode,
    required this.purpose,
    required this.sourceLabel,
    required this.running,
    this.startedAt,
    this.lastExitCode,
    this.sharedWithRunning = const [],
    this.log = const [],
    this.options = const {},
    this.ready = false,
    this.actions = const [],
  });

  factory AiCamera.fromJson(Map<String, dynamic> json) => AiCamera(
    key: _s(json['key']),
    name: _s(json['name']),
    mode: _s(json['mode']),
    purpose: _s(json['purpose']),
    sourceLabel: _s(json['sourceLabel']),
    running: json['running'] == true,
    startedAt: _ts(json['startedAt']),
    lastExitCode: (_map(json['lastExit'])['code'] as num?)?.toInt(),
    sharedWithRunning: [
      for (final k in (json['sharedWithRunning'] as List? ?? const [])) '$k',
    ],
    log: [for (final l in (json['log'] as List? ?? const [])) '$l'],
    options: _map(json['options']),
    ready: json['ready'] == true,
    actions: [
      for (final a in _list(json['actions']))
        AiCameraAction(
          key: _s(a['key']),
          label: _s(a['label']),
          toggle: a['toggle'] == true,
          on: a['on'] == true,
          offline: a['offline'] == true,
        ),
    ],
  );

  final String key;
  final String name;
  final String mode;
  final String purpose;
  final String sourceLabel;
  final bool running;
  final DateTime? startedAt;
  final int? lastExitCode;

  /// Các camera khác đang chạy trên cùng camera vật lý (bật camera này sẽ dừng chúng).
  final List<String> sharedWithRunning;
  final List<String> log;
  final Map<String, dynamic> options;

  /// AI đã tải xong model và có khung hình đầu tiên.
  final bool ready;

  /// Nút trong app thay cho phím trên cửa sổ camera (A, D, G, +, -...).
  final List<AiCameraAction> actions;

  /// Đang chạy nhưng còn tải model.
  bool get loading => running && !ready;

  bool get crashed => !running && lastExitCode != null && lastExitCode != 0;
}

class AiCameraAction {
  const AiCameraAction({
    required this.key,
    required this.label,
    this.toggle = false,
    this.on = false,
    this.offline = false,
  });

  final String key;
  final String label;

  /// Nút bật / tắt: [on] là trạng thái hiện tại (app tô màu nút đang BẬT).
  final bool toggle;
  final bool on;

  /// Bấm được cả khi camera chưa chạy AI (vd. "Thông báo người lạ").
  final bool offline;
}

class AiCameraList {
  const AiCameraList({
    required this.realsense,
    required this.cameras,
    required this.enroll,
  });

  factory AiCameraList.fromJson(Map<String, dynamic> json) => AiCameraList(
    realsense: json['realsense'] == true,
    cameras: _list(json['cameras']).map(AiCamera.fromJson).toList(),
    enroll: AiCamera.fromJson(_map(json['enroll'])),
  );

  final bool realsense;
  final List<AiCamera> cameras;
  final AiCamera enroll;
}

// ───────────────────────────────────────────────────────── khuôn mặt

class FaceProfile {
  const FaceProfile({
    required this.id,
    required this.name,
    required this.samples,
    required this.learnedSamples,
    this.trainedAt,
  });

  factory FaceProfile.fromJson(Map<String, dynamic> json) => FaceProfile(
    id: _s(json['id']),
    name: _s(json['name']),
    samples: _i(json['samples']),
    learnedSamples: _i(json['learnedSamples']),
    trainedAt: _ts(json['trainedAt']),
  );

  final String id;
  final String name;
  final int samples;
  final int learnedSamples;
  final DateTime? trainedAt;
}

class FaceOverview {
  const FaceOverview({required this.faces, required this.enroll});

  factory FaceOverview.fromJson(Map<String, dynamic> json) => FaceOverview(
    faces: _list(json['faces']).map(FaceProfile.fromJson).toList(),
    enroll: AiCamera.fromJson(_map(json['enroll'])),
  );

  final List<FaceProfile> faces;
  final AiCamera enroll;
}

// ───────────────────────────────────────────────────────── phòng con

class PlaySession {
  const PlaySession({
    required this.id,
    required this.device,
    required this.deviceName,
    required this.seconds,
    required this.status,
    required this.remainingSeconds,
    this.start,
    this.end,
    this.offOk,
    this.offMessage,
  });

  factory PlaySession.fromJson(Map<String, dynamic> json) => PlaySession(
    id: _s(json['id']),
    device: _s(json['device']),
    deviceName: _s(json['deviceName']),
    seconds: _d(json['seconds']),
    status: _s(json['status']),
    remainingSeconds: _d(json['remainingSeconds']),
    start: _ts(json['start']),
    end: _ts(json['end']),
    offOk: json['offOk'] as bool?,
    offMessage: json['offMessage'] as String?,
  );

  final String id;
  final String device;
  final String deviceName;
  final double seconds;
  final String status;
  final double remainingSeconds;
  final DateTime? start;
  final DateTime? end;
  final bool? offOk;
  final String? offMessage;

  bool get isRunning => status == 'running';
}

class StudyHistoryItem {
  const StudyHistoryItem({
    required this.isConversion,
    this.at,
    this.studySeconds = 0,
    this.rewardSeconds = 0,
    this.studyMinutes = 0,
    this.playMinutes = 0,
    this.session,
  });

  factory StudyHistoryItem.fromJson(Map<String, dynamic> json) {
    final conversion = json['type'] == 'convert';
    return StudyHistoryItem(
      isConversion: conversion,
      at: _ts(json['at']),
      studySeconds: _d(json['studySeconds']),
      rewardSeconds: _d(json['rewardSeconds']),
      studyMinutes: _d(json['studyMinutes']),
      playMinutes: _d(json['playMinutes']),
      session: conversion ? null : PlaySession.fromJson(json),
    );
  }

  final bool isConversion;
  final DateTime? at;
  final double studySeconds;
  final double rewardSeconds;
  final double studyMinutes;
  final double playMinutes;
  final PlaySession? session;
}

class StudyDay {
  const StudyDay({required this.day, required this.seconds});

  factory StudyDay.fromJson(Map<String, dynamic> json) => StudyDay(
    day: DateTime.tryParse(_s(json['day'])) ?? DateTime.now(),
    seconds: _d(json['seconds']),
  );

  final DateTime day;
  final double seconds;
}

class ChildStudy {
  const ChildStudy({
    required this.id,
    required this.name,
    required this.todaySeconds,
    required this.totalSeconds,
    required this.availableSeconds,
    required this.rewardSeconds,
    required this.week,
    required this.history,
    this.running,
    this.lastStudyAt,
  });

  factory ChildStudy.fromJson(Map<String, dynamic> json) => ChildStudy(
    id: _s(json['id']),
    name: _s(json['name']),
    todaySeconds: _d(json['todaySeconds']),
    totalSeconds: _d(json['totalSeconds']),
    availableSeconds: _d(json['availableSeconds']),
    rewardSeconds: _d(json['rewardSeconds']),
    week: _list(json['week']).map(StudyDay.fromJson).toList(),
    history: _list(json['history']).map(StudyHistoryItem.fromJson).toList(),
    running: json['running'] is Map
        ? PlaySession.fromJson(_map(json['running']))
        : null,
    lastStudyAt: _ts(json['lastStudyAt']),
  );

  final String id;
  final String name;
  final double todaySeconds;
  final double totalSeconds;
  final double availableSeconds;
  final double rewardSeconds;
  final List<StudyDay> week;
  final List<StudyHistoryItem> history;
  final PlaySession? running;
  final DateTime? lastStudyAt;
}

class StudyOverview {
  const StudyOverview({
    required this.studyMinutes,
    required this.playMinutes,
    required this.pinRequired,
    required this.requireBook,
    required this.camera,
    required this.children,
  });

  factory StudyOverview.fromJson(Map<String, dynamic> json) {
    final ratio = _map(json['ratio']);
    return StudyOverview(
      studyMinutes: _d(ratio['studyMinutes']),
      playMinutes: _d(ratio['playMinutes']),
      pinRequired: json['pinRequired'] == true,
      requireBook: json['requireBook'] != false,
      camera: AiCamera.fromJson(_map(json['camera'])),
      children: _list(json['children']).map(ChildStudy.fromJson).toList(),
    );
  }

  final double studyMinutes;
  final double playMinutes;
  final bool pinRequired;
  final bool requireBook;
  final AiCamera camera;
  final List<ChildStudy> children;
}

// ───────────────────────────────────────────────────────── garage

class AllowedPlate {
  const AllowedPlate({
    required this.plate,
    required this.display,
    required this.owner,
    required this.note,
  });

  factory AllowedPlate.fromJson(Map<String, dynamic> json) => AllowedPlate(
    plate: _s(json['plate']),
    display: _s(json['display']),
    owner: _s(json['owner']),
    note: _s(json['note']),
  );

  final String plate;
  final String display;
  final String owner;
  final String note;
}

enum PlateVerdict { opened, allowed, spoof, unknown }

class PlateEvent {
  const PlateEvent({
    required this.display,
    required this.owner,
    required this.verdict,
    required this.message,
    this.time,
  });

  factory PlateEvent.fromJson(Map<String, dynamic> json) => PlateEvent(
    display: _s(json['display']),
    owner: _s(json['owner']),
    verdict: switch (json['verdict']) {
      'OPENED' => PlateVerdict.opened,
      'ALLOWED' => PlateVerdict.allowed,
      'SPOOF' => PlateVerdict.spoof,
      _ => PlateVerdict.unknown,
    },
    message: _s(json['message']),
    time: _ts(json['time']),
  );

  final String display;
  final String owner;
  final PlateVerdict verdict;
  final String message;
  final DateTime? time;
}

class GarageOverview {
  const GarageOverview({
    required this.antiSpoof,
    required this.plates,
    required this.events,
    required this.camera,
  });

  factory GarageOverview.fromJson(Map<String, dynamic> json) => GarageOverview(
    antiSpoof: json['antiSpoof'] == true,
    plates: _list(json['plates']).map(AllowedPlate.fromJson).toList(),
    events: _list(json['events']).map(PlateEvent.fromJson).toList(),
    camera: AiCamera.fromJson(_map(json['camera'])),
  );

  final bool antiSpoof;
  final List<AllowedPlate> plates;
  final List<PlateEvent> events;
  final AiCamera camera;
}

// ───────────────────────────────────────────────────────── giám sát con

class MonitorSettings {
  const MonitorSettings({
    required this.active,
    required this.tvMinutes,
    required this.computerMinutes,
    required this.repeatMinutes,
    this.since,
  });

  factory MonitorSettings.fromJson(Map<String, dynamic> json) =>
      MonitorSettings(
        active: json['active'] == true,
        tvMinutes: _d(json['alert_minutes']),
        computerMinutes: _d(json['computer_alert_minutes']),
        repeatMinutes: _d(json['repeat_minutes']),
        since: (json['since'] as num?) != null && _d(json['since']) > 0
            ? _ts(json['since'])
            : null,
      );

  final bool active;
  final double tvMinutes;
  final double computerMinutes;
  final double repeatMinutes;
  final DateTime? since;
}

/// `data/tv/live.json` của Camera giám sát (rỗng khi camera chưa chạy).
class MonitorLive {
  const MonitorLive({
    required this.available,
    this.updatedAt,
    this.people = 0,
    this.tv = '',
    this.watching = false,
    this.counting = false,
    this.continuousSeconds = 0,
    this.todaySeconds = 0,
    this.computers = 0,
    this.computerInUse = false,
    this.computerCounting = false,
    this.computerContinuousSeconds = 0,
    this.computerTodaySeconds = 0,
  });

  factory MonitorLive.fromJson(Map<String, dynamic> json) {
    if (json.isEmpty) return const MonitorLive(available: false);
    return MonitorLive(
      available: true,
      updatedAt: _ts(json['updated_at']),
      people: _i(json['people']),
      tv: _s(json['tv']),
      watching: json['watching'] == true,
      counting: json['counting'] == true,
      continuousSeconds: _d(json['continuous_seconds']),
      todaySeconds: _d(json['today_seconds']),
      computers: (json['computers'] as List?)?.length ?? 0,
      computerInUse: json['computer_in_use'] == true,
      computerCounting: json['computer_counting'] == true,
      computerContinuousSeconds: _d(json['computer_continuous_seconds']),
      computerTodaySeconds: _d(json['computer_today_seconds']),
    );
  }

  final bool available;
  final DateTime? updatedAt;
  final int people;

  /// ON | OFF | NO_TV | CAMERA_ON_TV
  final String tv;
  final bool watching;
  final bool counting;
  final double continuousSeconds;
  final double todaySeconds;
  final int computers;
  final bool computerInUse;
  final bool computerCounting;
  final double computerContinuousSeconds;
  final double computerTodaySeconds;

  /// live.json cập nhật mỗi giây; quá 10 giây = camera đã dừng.
  bool get stale =>
      updatedAt == null ||
      DateTime.now().difference(updatedAt!) > const Duration(seconds: 10);
}

class MonitorStatus {
  const MonitorStatus({
    required this.mode,
    required this.settings,
    required this.live,
  });

  factory MonitorStatus.fromJson(Map<String, dynamic> json) => MonitorStatus(
    mode: _s(json['mode']),
    settings: MonitorSettings.fromJson(_map(json['settings'])),
    live: MonitorLive.fromJson(_map(json['live'])),
  );

  final String mode;
  final MonitorSettings settings;
  final MonitorLive live;
}

class MonitorAlert {
  const MonitorAlert({
    required this.device,
    required this.message,
    required this.thresholdMinutes,
    required this.watchedSeconds,
    required this.canPowerOff,
    this.time,
  });

  factory MonitorAlert.fromJson(Map<String, dynamic> json) => MonitorAlert(
    device: _s(json['device']),
    message: _s(json['message']),
    thresholdMinutes: _d(json['threshold_minutes']),
    watchedSeconds: _d(json['watched_seconds']),
    canPowerOff: (json['actions'] as List? ?? const []).contains('POWER_OFF'),
    time: _ts(json['time']),
  );

  final String device;
  final String message;
  final double thresholdMinutes;
  final double watchedSeconds;
  final bool canPowerOff;
  final DateTime? time;

  bool get isComputer => device == 'computer';
}

/// Một thông báo của camera AI cần hiện lên thanh thông báo của tablet.
class PerceptionNotification {
  const PerceptionNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.message,
    required this.time,
  });

  factory PerceptionNotification.fromJson(Map<String, dynamic> json) =>
      PerceptionNotification(
        id: _s(json['id']),
        kind: _s(json['kind']),
        title: _s(json['title']),
        message: _s(json['message']),
        time: _d(json['time']),
      );

  final String id;

  /// SCREEN_TIME (con xem TV / chơi máy tính quá giờ) | UNKNOWN_PERSON |
  /// FACE_SPOOF (khuôn mặt giả mạo: ảnh in / màn hình trước camera).
  final String kind;
  final String title;
  final String message;

  /// Giây epoch theo đồng hồ máy chạy perception service.
  final double time;
}

class PerceptionNotifications {
  const PerceptionNotifications({required this.now, required this.items});

  factory PerceptionNotifications.fromJson(Map<String, dynamic> json) =>
      PerceptionNotifications(
        now: _d(json['now']),
        items: _list(
          json['items'],
        ).map(PerceptionNotification.fromJson).toList(),
      );

  final double now;
  final List<PerceptionNotification> items;
}

/// 125 giây -> "02:05", 3725 -> "1:02:05" (giống fmt_duration của perception).
String formatDuration(num seconds) {
  final total = seconds.round().clamp(0, 1 << 31);
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

/// 5400 giây -> "1 giờ 30 phút", 300 -> "5 phút", 20 -> "20 giây".
String formatMinutesText(num seconds) {
  final total = seconds.round();
  if (total < 60) return '$total giây';
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  if (h == 0) return '$m phút';
  return m == 0 ? '$h giờ' : '$h giờ $m phút';
}

String formatNumber(num v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
