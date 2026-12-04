/// Trợ lý chẩn đoán bảo trì — khớp kiểu `Assistant*` trong
/// `frontend_hesta/src/types/maintenance.ts`. Khối (block) giữ dạng Map vì có
/// nhiều loại; widget đọc theo `type`.
library;

typedef AssistantBlock = Map<String, dynamic>;

List<AssistantBlock> _blocks(Object? raw) => [
  for (final b in (raw as List? ?? const []))
    if (b is Map) Map<String, dynamic>.from(b),
];

class AssistantMessage {
  const AssistantMessage({
    required this.id,
    required this.fromUser,
    required this.blocks,
  });

  factory AssistantMessage.fromJson(Map<String, dynamic> json) =>
      AssistantMessage(
        id: json['id']?.toString() ?? '',
        fromUser: json['role']?.toString().toUpperCase() == 'USER',
        blocks: _blocks(json['blocks']),
      );

  final String id;
  final bool fromUser;
  final List<AssistantBlock> blocks;
}

class AssistantConversation {
  const AssistantConversation({
    required this.id,
    required this.state,
    required this.status,
    required this.messages,
    this.deviceId,
    this.ticketId,
    this.manualFallbackNote,
    this.userRating,
  });

  factory AssistantConversation.fromJson(Map<String, dynamic> json) =>
      AssistantConversation(
        id: json['id']?.toString() ?? '',
        state: json['state']?.toString() ?? 'SELECT_DEVICE',
        status: json['status']?.toString() ?? 'ACTIVE',
        deviceId: json['deviceId']?.toString(),
        ticketId: json['ticketId']?.toString(),
        manualFallbackNote: json['manualFallbackNote']?.toString(),
        userRating: (json['userRating'] as num?)?.toInt(),
        messages: [
          for (final m in (json['messages'] as List? ?? const []))
            if (m is Map)
              AssistantMessage.fromJson(Map<String, dynamic>.from(m)),
        ],
      );

  final String id;
  final String state;
  final String status;
  final String? deviceId;
  final String? ticketId;
  final String? manualFallbackNote;
  final int? userRating;
  final List<AssistantMessage> messages;

  bool get isActive => status == 'ACTIVE';

  AssistantConversation copyWith({
    String? state,
    String? status,
    String? ticketId,
    String? deviceId,
    String? manualFallbackNote,
    int? userRating,
    List<AssistantMessage>? messages,
  }) => AssistantConversation(
    id: id,
    state: state ?? this.state,
    status: status ?? this.status,
    deviceId: deviceId ?? this.deviceId,
    ticketId: ticketId ?? this.ticketId,
    manualFallbackNote: manualFallbackNote ?? this.manualFallbackNote,
    userRating: userRating ?? this.userRating,
    messages: messages ?? this.messages,
  );
}

class AssistantReply {
  const AssistantReply({
    required this.state,
    required this.status,
    required this.blocks,
    this.ticketId,
    this.manualFallbackNote,
  });

  factory AssistantReply.fromJson(Map<String, dynamic> json) => AssistantReply(
    state: json['state']?.toString() ?? '',
    status: json['status']?.toString() ?? 'ACTIVE',
    ticketId: json['ticketId']?.toString(),
    manualFallbackNote: json['manualFallbackNote']?.toString(),
    blocks: _blocks(json['blocks']),
  );

  final String state;
  final String status;
  final String? ticketId;
  final String? manualFallbackNote;
  final List<AssistantBlock> blocks;
}

class AssistantConfirmResult {
  const AssistantConfirmResult({
    required this.state,
    required this.status,
    required this.ticketId,
    required this.ticketCode,
    required this.blocks,
  });

  factory AssistantConfirmResult.fromJson(Map<String, dynamic> json) {
    final ticket = json['ticket'] is Map
        ? Map<String, dynamic>.from(json['ticket'] as Map)
        : const <String, dynamic>{};
    return AssistantConfirmResult(
      state: json['state']?.toString() ?? 'TICKET_CREATED',
      status: json['status']?.toString() ?? 'ESCALATED',
      ticketId: ticket['id']?.toString() ?? '',
      ticketCode: ticket['code']?.toString() ?? '',
      blocks: _blocks(json['blocks']),
    );
  }

  final String state;
  final String status;
  final String ticketId;
  final String ticketCode;
  final List<AssistantBlock> blocks;
}
