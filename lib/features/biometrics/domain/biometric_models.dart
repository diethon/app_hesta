import 'package:flutter/foundation.dart';

/// Trạng thái vân tay (backend `home_fingerprints.status`).
enum FingerprintStatus {
  enrolling,
  active,
  failed,
  cancelled;

  static FingerprintStatus parse(Object? raw) => switch ('$raw'.toUpperCase()) {
    'ACTIVE' => FingerprintStatus.active,
    'FAILED' => FingerprintStatus.failed,
    'CANCELLED' => FingerprintStatus.cancelled,
    _ => FingerprintStatus.enrolling,
  };
}

/// Trạng thái hồ sơ khuôn mặt (backend `home_face_profiles.status`).
enum FaceProfileStatus {
  pendingTraining,
  training,
  trained,
  failed;

  static FaceProfileStatus parse(Object? raw) => switch ('$raw'.toUpperCase()) {
    'TRAINING' => FaceProfileStatus.training,
    'TRAINED' => FaceProfileStatus.trained,
    'FAILED' => FaceProfileStatus.failed,
    _ => FaceProfileStatus.pendingTraining,
  };

  bool get isLearning =>
      this == FaceProfileStatus.pendingTraining ||
      this == FaceProfileStatus.training;

  String get label => switch (this) {
    FaceProfileStatus.pendingTraining => 'Chờ AI học',
    FaceProfileStatus.training => 'AI đang học',
    FaceProfileStatus.trained => 'Đã học',
    FaceProfileStatus.failed => 'Cần quay lại',
  };
}

/// Bước đăng ký vân tay do ESP32 báo về (`progressStep`).
abstract final class FingerprintStep {
  static const sending = 'SENDING';
  static const placeFinger1 = 'PLACE_FINGER_1';
  static const removeFinger = 'REMOVE_FINGER';
  static const placeFinger2 = 'PLACE_FINGER_2';
  static const retryRemove = 'RETRY_REMOVE_FINGER';
  static const done = 'DONE';
}

DateTime? _date(Object? raw) =>
    raw == null ? null : DateTime.tryParse('$raw')?.toLocal();

String? _str(Object? raw) => raw == null || '$raw'.isEmpty ? null : '$raw';

int? _int(Object? raw) => raw is num ? raw.toInt() : int.tryParse('$raw');

double? _double(Object? raw) =>
    raw is num ? raw.toDouble() : double.tryParse('$raw');

@immutable
class BiometricDoor {
  const BiometricDoor({
    required this.id,
    required this.name,
    this.deviceType,
    this.roomName,
    this.status,
  });

  factory BiometricDoor.fromJson(Map<String, dynamic> json) => BiometricDoor(
    id: '${json['id']}',
    name: _str(json['name']) ?? 'Cửa',
    deviceType: _str(json['deviceType']),
    roomName: _str(json['roomName']),
    status: _str(json['status']),
  );

  final String id;
  final String name;
  final String? deviceType;
  final String? roomName;
  final String? status;

  bool get isOnline => status == null || status!.toUpperCase() == 'ONLINE';

  String get displayName => roomName == null ? name : '$name · $roomName';
}

@immutable
class BiometricMember {
  const BiometricMember({
    required this.userId,
    required this.fullName,
    this.email,
  });

  factory BiometricMember.fromJson(Map<String, dynamic> json) =>
      BiometricMember(
        userId: '${json['userId']}',
        fullName: _str(json['fullName']) ?? 'Thành viên',
        email: _str(json['email']),
      );

  final String userId;
  final String fullName;
  final String? email;
}

@immutable
class Fingerprint {
  const Fingerprint({
    required this.id,
    required this.doorDeviceId,
    required this.fingerprintId,
    required this.label,
    required this.status,
    this.doorName,
    this.userId,
    this.memberName,
    this.progressStep,
    this.message,
    this.lastUsedAt,
    this.createdAt,
  });

  factory Fingerprint.fromJson(Map<String, dynamic> json) => Fingerprint(
    id: '${json['id']}',
    doorDeviceId: '${json['doorDeviceId']}',
    doorName: _str(json['doorName']),
    fingerprintId: _int(json['fingerprintId']) ?? 0,
    userId: _str(json['userId']),
    memberName: _str(json['memberName']),
    label: _str(json['label']) ?? 'Vân tay',
    status: FingerprintStatus.parse(json['status']),
    progressStep: _str(json['progressStep']),
    message: _str(json['message']),
    lastUsedAt: _date(json['lastUsedAt']),
    createdAt: _date(json['createdAt']),
  );

  final String id;
  final String doorDeviceId;
  final String? doorName;
  final int fingerprintId;
  final String? userId;
  final String? memberName;
  final String label;
  final FingerprintStatus status;
  final String? progressStep;
  final String? message;
  final DateTime? lastUsedAt;
  final DateTime? createdAt;

  bool get isFinished => status != FingerprintStatus.enrolling;
}

@immutable
class FaceProfile {
  const FaceProfile({
    required this.id,
    required this.displayName,
    required this.status,
    required this.unlockEnabled,
    this.userId,
    this.memberName,
    this.doorDeviceId,
    this.doorName,
    this.hasSample = false,
    this.sampleVersion = 1,
    this.trainedVersion = 0,
    this.samplesUsed,
    this.qualityScore,
    this.trainingMessage,
    this.trainedAt,
    this.lastSeenAt,
  });

  factory FaceProfile.fromJson(Map<String, dynamic> json) => FaceProfile(
    id: '${json['id']}',
    userId: _str(json['userId']),
    memberName: _str(json['memberName']),
    displayName: _str(json['displayName']) ?? 'Khuôn mặt',
    status: FaceProfileStatus.parse(json['status']),
    unlockEnabled: json['unlockEnabled'] != false,
    doorDeviceId: _str(json['doorDeviceId']),
    doorName: _str(json['doorName']),
    hasSample: json['hasSample'] == true,
    sampleVersion: _int(json['sampleVersion']) ?? 1,
    trainedVersion: _int(json['trainedVersion']) ?? 0,
    samplesUsed: _int(json['samplesUsed']),
    qualityScore: _double(json['qualityScore']),
    trainingMessage: _str(json['trainingMessage']),
    trainedAt: _date(json['trainedAt']),
    lastSeenAt: _date(json['lastSeenAt']),
  );

  final String id;
  final String? userId;
  final String? memberName;
  final String displayName;
  final FaceProfileStatus status;
  final bool unlockEnabled;
  final String? doorDeviceId;
  final String? doorName;
  final bool hasSample;
  final int sampleVersion;
  final int trainedVersion;
  final int? samplesUsed;
  final double? qualityScore;
  final String? trainingMessage;
  final DateTime? trainedAt;
  final DateTime? lastSeenAt;
}

@immutable
class BiometricOverview {
  const BiometricOverview({
    required this.homeId,
    required this.canEdit,
    this.doors = const [],
    this.members = const [],
    this.fingerprints = const [],
    this.faceProfiles = const [],
  });

  factory BiometricOverview.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) parse) => [
      for (final item in (json[key] as List?) ?? const [])
        if (item is Map) parse(Map<String, dynamic>.from(item)),
    ];
    return BiometricOverview(
      homeId: '${json['homeId']}',
      canEdit: json['canEdit'] == true,
      doors: list('doors', BiometricDoor.fromJson),
      members: list('members', BiometricMember.fromJson),
      fingerprints: list('fingerprints', Fingerprint.fromJson),
      faceProfiles: list('faceProfiles', FaceProfile.fromJson),
    );
  }

  final String homeId;
  final bool canEdit;
  final List<BiometricDoor> doors;
  final List<BiometricMember> members;
  final List<Fingerprint> fingerprints;
  final List<FaceProfile> faceProfiles;

  BiometricDoor? door(String? id) {
    for (final d in doors) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// Vân tay đã có hoặc đang đăng ký (không tính các lần thất bại / đã hủy).
  List<Fingerprint> get liveFingerprints => fingerprints
      .where(
        (f) =>
            f.status == FingerprintStatus.active ||
            f.status == FingerprintStatus.enrolling,
      )
      .toList();

  BiometricOverview copyWith({
    List<Fingerprint>? fingerprints,
    List<FaceProfile>? faceProfiles,
  }) => BiometricOverview(
    homeId: homeId,
    canEdit: canEdit,
    doors: doors,
    members: members,
    fingerprints: fingerprints ?? this.fingerprints,
    faceProfiles: faceProfiles ?? this.faceProfiles,
  );
}

@immutable
class BiometricAccessLog {
  const BiometricAccessLog({
    required this.id,
    required this.method,
    required this.result,
    this.personLabel,
    this.confidence,
    this.detail,
    this.createdAt,
  });

  factory BiometricAccessLog.fromJson(Map<String, dynamic> json) =>
      BiometricAccessLog(
        id: '${json['id']}',
        method: _str(json['method']) ?? 'FINGERPRINT',
        result: _str(json['result']) ?? '',
        personLabel: _str(json['personLabel']),
        confidence: _double(json['confidence']),
        detail: _str(json['detail']),
        createdAt: _date(json['createdAt']),
      );

  final String id;
  final String method; // FINGERPRINT | FACE
  final String
  result; // UNLOCKED, REJECTED, UNKNOWN_PERSON, RECOGNIZED, LOCKOUT, UNLOCK_FAILED
  final String? personLabel;
  final double? confidence;
  final String? detail;
  final DateTime? createdAt;

  bool get isFace => method.toUpperCase() == 'FACE';

  bool get isSuccess => result.toUpperCase() == 'UNLOCKED';
}
