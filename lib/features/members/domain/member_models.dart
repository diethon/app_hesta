/// Thành viên trong nhà và cấu hình phân quyền — khớp DTO của backend_hesta
/// (`/api/v1/homes/{homeId}/members`, `/members/{userId}/access`) và web
/// (`frontend_hesta/src/services/homeApi.ts`).
library;

enum MemberRole {
  owner('OWNER', 'Chủ nhà'),
  member('MEMBER', 'Thành viên');

  const MemberRole(this.api, this.label);

  final String api;
  final String label;

  static MemberRole parse(Object? value) =>
      value?.toString().toUpperCase() == 'OWNER' ? owner : member;
}

enum AccessScope {
  all('ALL'),
  custom('CUSTOM');

  const AccessScope(this.api);

  final String api;

  static AccessScope parse(Object? value) =>
      value?.toString().toUpperCase() == 'CUSTOM' ? custom : all;
}

enum AccessLevel {
  none('NONE', 'Không', 0),
  view('VIEW', 'Xem', 1),
  control('CONTROL', 'Điều khiển', 2);

  const AccessLevel(this.api, this.label, this.rank);

  final String api;
  final String label;
  final int rank;

  static AccessLevel parse(Object? value) {
    switch (value?.toString().toUpperCase()) {
      case 'CONTROL':
        return control;
      case 'VIEW':
        return view;
      default:
        return none;
    }
  }
}

String _str(Object? v) => v?.toString() ?? '';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse(_str(v));

/// Bỏ hậu tố kỹ thuật (VD "Nguyễn Văn A (OWNER)") giống `sanitizeMemberName`.
String cleanMemberName(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return 'Thành viên';
  return trimmed.replaceAll(RegExp(r'\s*\((OWNER|MEMBER)\)$'), '');
}

class HomeMember {
  const HomeMember({
    required this.id,
    required this.fullName,
    required this.role,
    this.email,
    this.avatarUrl,
    this.joinedAt,
    this.accessScope = AccessScope.all,
    this.roomCount,
    this.deviceOverrideCount,
  });

  factory HomeMember.fromJson(Map<String, dynamic> json) {
    final summary = json['accessSummary'];
    final summaryMap = summary is Map ? summary : const {};
    return HomeMember(
      id: _str(json['id'] ?? json['userId']),
      fullName: cleanMemberName(_str(json['fullName'] ?? json['name'])),
      email: json['email']?.toString(),
      avatarUrl: json['avatarUrl']?.toString(),
      role: MemberRole.parse(json['role']),
      joinedAt: DateTime.tryParse(_str(json['joinedAt']))?.toLocal(),
      accessScope: AccessScope.parse(
        json['accessScope'] ?? summaryMap['scope'],
      ),
      roomCount: _int(json['accessRoomCount'] ?? summaryMap['roomCount']),
      deviceOverrideCount: _int(
        json['accessDeviceOverrideCount'] ?? summaryMap['deviceCount'],
      ),
    );
  }

  final String id;
  final String fullName;
  final String? email;
  final String? avatarUrl;
  final MemberRole role;
  final DateTime? joinedAt;
  final AccessScope accessScope;
  final int? roomCount;
  final int? deviceOverrideCount;

  bool get isOwner => role == MemberRole.owner;

  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    return String.fromCharCode(parts.last.runes.first).toUpperCase();
  }

  /// Mô tả ngắn phạm vi quyền, hiển thị dưới tên.
  String get accessLabel {
    if (isOwner) return 'Toàn quyền';
    if (accessScope == AccessScope.all) return 'Toàn bộ nhà';
    final parts = <String>[
      if ((roomCount ?? 0) > 0) '$roomCount phòng',
      if ((deviceOverrideCount ?? 0) > 0) '$deviceOverrideCount thiết bị riêng',
    ];
    return parts.isEmpty ? 'Tuỳ chỉnh' : 'Tuỳ chỉnh · ${parts.join(', ')}';
  }

  HomeMember copyWith({MemberRole? role}) => HomeMember(
    id: id,
    fullName: fullName,
    email: email,
    avatarUrl: avatarUrl,
    role: role ?? this.role,
    joinedAt: joinedAt,
    accessScope: accessScope,
    roomCount: roomCount,
    deviceOverrideCount: deviceOverrideCount,
  );
}

class MemberRoomAccess {
  const MemberRoomAccess({
    required this.roomId,
    required this.roomName,
    required this.level,
  });

  factory MemberRoomAccess.fromJson(Map<String, dynamic> json) =>
      MemberRoomAccess(
        roomId: _str(json['roomId']),
        roomName: _str(json['roomName']).isEmpty
            ? 'Phòng'
            : _str(json['roomName']),
        level: AccessLevel.parse(json['level']),
      );

  final String roomId;
  final String roomName;
  final AccessLevel level;
}

class MemberDeviceAccess {
  const MemberDeviceAccess({
    required this.deviceId,
    required this.deviceName,
    this.roomId,
    this.roomName,
    this.overrideLevel,
  });

  factory MemberDeviceAccess.fromJson(Map<String, dynamic> json) {
    final isOverride = json['isOverride'] == true || json['override'] == true;
    return MemberDeviceAccess(
      deviceId: _str(json['deviceId']),
      deviceName: _str(json['deviceName']).isEmpty
          ? 'Thiết bị'
          : _str(json['deviceName']),
      roomId: json['roomId']?.toString(),
      roomName: json['roomName']?.toString(),
      overrideLevel: isOverride && json['level'] != null
          ? AccessLevel.parse(json['level'])
          : null,
    );
  }

  final String deviceId;
  final String deviceName;
  final String? roomId;
  final String? roomName;

  /// `null` = kế thừa quyền của phòng.
  final AccessLevel? overrideLevel;
}

class MemberAccessDetail {
  const MemberAccessDetail({
    required this.memberUserId,
    required this.fullName,
    required this.role,
    required this.scope,
    required this.version,
    required this.readOnly,
    required this.rooms,
    required this.devices,
  });

  factory MemberAccessDetail.fromJson(
    Map<String, dynamic> json,
  ) => MemberAccessDetail(
    memberUserId: _str(json['memberUserId'] ?? json['memberId']),
    fullName: cleanMemberName(_str(json['fullName'])),
    role: MemberRole.parse(json['role']),
    scope: AccessScope.parse(json['scope']),
    version: _str(json['version']).isEmpty ? '1' : _str(json['version']),
    readOnly: json['readOnly'] == true,
    rooms: [
      for (final r in (json['rooms'] as List? ?? const []))
        if (r is Map) MemberRoomAccess.fromJson(Map<String, dynamic>.from(r)),
    ],
    devices: [
      for (final d in (json['devices'] as List? ?? const []))
        if (d is Map) MemberDeviceAccess.fromJson(Map<String, dynamic>.from(d)),
    ],
  );

  final String memberUserId;
  final String fullName;
  final MemberRole role;
  final AccessScope scope;
  final String version;
  final bool readOnly;
  final List<MemberRoomAccess> rooms;
  final List<MemberDeviceAccess> devices;
}

class MemberAccessUpdate {
  const MemberAccessUpdate({
    required this.scope,
    required this.version,
    required this.rooms,
    required this.deviceOverrides,
  });

  final AccessScope scope;
  final String version;
  final Map<String, AccessLevel> rooms;
  final Map<String, AccessLevel> deviceOverrides;

  Map<String, dynamic> toJson() => {
    'scope': scope.api,
    'version': version,
    'rooms': [
      for (final e in rooms.entries) {'roomId': e.key, 'level': e.value.api},
    ],
    'devices': [
      for (final e in deviceOverrides.entries)
        {'deviceId': e.key, 'level': e.value.api},
    ],
  };
}

class HomeInvitation {
  const HomeInvitation({
    required this.inviteCode,
    required this.inviteToken,
    this.expiresAt,
    this.emailSent = false,
  });

  factory HomeInvitation.fromJson(Map<String, dynamic> json) => HomeInvitation(
    inviteCode: _str(json['inviteCode']),
    inviteToken: _str(json['inviteToken']),
    expiresAt: DateTime.tryParse(_str(json['expiresAt']))?.toLocal(),
    emailSent: json['emailSent'] == true,
  );

  final String inviteCode;
  final String inviteToken;
  final DateTime? expiresAt;
  final bool emailSent;

  /// Liên kết tham gia giống thư mời của backend (`/join?token=…`).
  String get joinLink =>
      '$kWebBaseUrl/join?token=${Uri.encodeQueryComponent(inviteToken)}';
}

/// Địa chỉ web Hesta — dùng cho liên kết mời.
const kWebBaseUrl = String.fromEnvironment(
  'WEB_BASE_URL',
  defaultValue: 'https://hesta.homes',
);
