import 'package:flutter/foundation.dart';

/// IDLE / COUNTDOWN / WARNING / LOCKED_OUT, as the backend sends it.
enum GuardianStatus { idle, countdown, warning, lockedOut }

GuardianStatus _status(Object? raw) => switch (raw?.toString()) {
  'COUNTDOWN' => GuardianStatus.countdown,
  'WARNING' => GuardianStatus.warning,
  'LOCKED_OUT' => GuardianStatus.lockedOut,
  _ => GuardianStatus.idle,
};

@immutable
class GuardianTargetDevice {
  const GuardianTargetDevice({required this.id, required this.name});

  final String id;
  final String name;
}

/// Backend ParentalGuardianRuleResponse (web types/guardian.ts).
@immutable
class GuardianRule {
  const GuardianRule({
    required this.id,
    required this.name,
    required this.targetDevices,
    required this.enabled,
    required this.parentAway,
    required this.allowedDurationMinutes,
    required this.warningMinutesBefore,
    required this.status,
    required this.remainingSeconds,
    required this.autoLockout,
    this.cameraDeviceId,
    this.cameraDeviceName,
    this.sessionExpiresAt,
  });

  factory GuardianRule.fromJson(Map<String, dynamic> json) => GuardianRule(
    id: '${json['id']}',
    name: '${json['name'] ?? ''}',
    targetDevices: [
      for (final d in (json['targetDevices'] as List? ?? const []))
        if (d is Map)
          GuardianTargetDevice(id: '${d['id']}', name: '${d['name'] ?? ''}'),
    ],
    cameraDeviceId: json['cameraDeviceId']?.toString(),
    cameraDeviceName: json['cameraDeviceName']?.toString(),
    enabled: json['enabled'] == true,
    parentAway: json['parentAway'] == true,
    allowedDurationMinutes:
        (json['allowedDurationMinutes'] as num?)?.toInt() ?? 0,
    warningMinutesBefore: (json['warningMinutesBefore'] as num?)?.toInt() ?? 0,
    status: _status(json['status']),
    sessionExpiresAt: DateTime.tryParse('${json['sessionExpiresAt']}'),
    remainingSeconds: (json['remainingSeconds'] as num?)?.toInt() ?? 0,
    autoLockout: json['autoLockout'] == true,
  );

  final String id;
  final String name;
  final List<GuardianTargetDevice> targetDevices;
  final String? cameraDeviceId;
  final String? cameraDeviceName;
  final bool enabled;
  final bool parentAway;
  final int allowedDurationMinutes;
  final int warningMinutesBefore;
  final GuardianStatus status;
  final DateTime? sessionExpiresAt;
  final int remainingSeconds;
  final bool autoLockout;

  bool get isCounting =>
      status == GuardianStatus.countdown || status == GuardianStatus.warning;
  bool get isLocked => status == GuardianStatus.lockedOut;
}

@immutable
class GuardianLog {
  const GuardianLog({
    required this.id,
    required this.eventType,
    required this.message,
    required this.recordedAt,
  });

  factory GuardianLog.fromJson(Map<String, dynamic> json) => GuardianLog(
    id: '${json['id']}',
    eventType: '${json['eventType'] ?? ''}',
    message: '${json['message'] ?? ''}',
    recordedAt:
        DateTime.tryParse('${json['recordedAt']}')?.toLocal() ?? DateTime.now(),
  );

  final String id;
  final String eventType;
  final String message;
  final DateTime recordedAt;
}

/// Body of create/update (CreateGuardianRuleInput on the web).
@immutable
class GuardianRuleInput {
  const GuardianRuleInput({
    required this.name,
    required this.targetDeviceIds,
    required this.allowedDurationMinutes,
    required this.warningMinutesBefore,
    required this.autoLockout,
    this.cameraDeviceId,
  });

  final String name;
  final List<String> targetDeviceIds;
  final String? cameraDeviceId;
  final int allowedDurationMinutes;
  final int warningMinutesBefore;
  final bool autoLockout;

  Map<String, dynamic> toJson() => {
    'name': name,
    'targetDeviceIds': targetDeviceIds,
    'cameraDeviceId': ?cameraDeviceId,
    'allowedDurationMinutes': allowedDurationMinutes,
    'warningMinutesBefore': warningMinutesBefore,
    'autoLockout': autoLockout,
  };
}
