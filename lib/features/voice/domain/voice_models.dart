/// Kiểu dữ liệu trao đổi với voice-service (FastAPI, `server.py` trong
/// backend_hesta/voice-service). Giữ đúng tên trường như web
/// (`frontend_hesta/src/services/voiceApi.ts`).
library;

/// Trạng thái hiển thị của trợ lý giọng nói, giống `VoiceState` trên web.
enum VoicePhase { idle, listening, processing, success, error }

class SubCommandResult {
  const SubCommandResult({
    required this.message,
    required this.success,
    this.action,
    this.room,
    this.deviceType,
    this.errorCode,
    this.status,
  });

  factory SubCommandResult.fromJson(Map<String, dynamic> json) {
    return SubCommandResult(
      message: _str(json['message']) ?? '',
      success: json['success'] == true,
      action: _str(json['action']),
      room: _str(json['room']),
      deviceType: _str(json['deviceType']),
      errorCode: _str(json['errorCode']),
      status: _str(json['status']),
    );
  }

  final String message;
  final bool success;
  final String? action;
  final String? room;
  final String? deviceType;
  final String? errorCode;
  final String? status;
}

class VoiceCommandResponse {
  const VoiceCommandResponse({
    required this.success,
    required this.message,
    this.transcript = '',
    this.action,
    this.room,
    this.deviceType,
    this.errorCode,
    this.status,
    this.totalDurationMs = 0,
    this.stepDurations = const {},
    this.audioUrl,
    this.audioData,
    this.subCommands = const [],
    this.needsFollowUp = false,
  });

  factory VoiceCommandResponse.fromJson(Map<String, dynamic> json) {
    final steps = json['stepDurations'];
    final subs = json['subCommands'];
    return VoiceCommandResponse(
      success: json['success'] == true,
      message: _str(json['message']) ?? '',
      transcript: _str(json['transcript']) ?? '',
      action: _str(json['action']),
      room: _str(json['room']),
      deviceType: _str(json['deviceType']),
      errorCode: _str(json['errorCode']),
      status: _str(json['status']),
      totalDurationMs: (json['totalDurationMs'] as num?)?.toDouble() ?? 0,
      stepDurations: steps is Map
          ? {
              for (final e in steps.entries)
                if (e.value is num)
                  e.key.toString(): (e.value as num).toDouble(),
            }
          : const {},
      audioUrl: _str(json['audioUrl']),
      audioData: _str(json['audioData']),
      subCommands: subs is List
          ? [
              for (final s in subs)
                if (s is Map)
                  SubCommandResult.fromJson(Map<String, dynamic>.from(s)),
            ]
          : const [],
      needsFollowUp: json['needsFollowUp'] == true,
    );
  }

  final bool success;
  final String message;
  final String transcript;
  final String? action;
  final String? room;
  final String? deviceType;
  final String? errorCode;
  final String? status;
  final double totalDurationMs;
  final Map<String, double> stepDurations;

  /// Đường dẫn tương đối `/api/voice/tts?text=...` trên voice-service.
  final String? audioUrl;

  /// Âm thanh trả lời dạng data URI (`data:audio/mpeg;base64,...`).
  final String? audioData;
  final List<SubCommandResult> subCommands;
  final bool needsFollowUp;
}

/// Kết quả hiển thị trong sheet + lịch sử, giống `VoiceResult` trên web.
class VoiceResult {
  const VoiceResult({
    required this.success,
    required this.message,
    required this.transcript,
    this.durationMs = 0,
    this.errorCode,
    this.status,
    this.subCommands = const [],
    this.audioPayload,
  });

  final bool success;
  final String message;
  final String transcript;
  final double durationMs;
  final String? errorCode;
  final String? status;
  final List<SubCommandResult> subCommands;

  /// Nguồn phát lại câu trả lời: data URI, URL tuyệt đối, hoặc asset
  /// dự phòng (`asset:audio/...mp3`). `null` = không có nguồn từ server.
  final String? audioPayload;
}

/// Lỗi HTTP từ voice-service. [toString] giữ đúng định dạng web
/// (`Voice service error: <status> - <body>`) để map thông báo giống hệt.
class VoiceServiceException implements Exception {
  const VoiceServiceException({this.statusCode, this.body = '', this.cause});

  /// `null` khi không tới được server (mất mạng, timeout, DNS...).
  final int? statusCode;
  final String body;
  final Object? cause;

  bool get isNetworkError => statusCode == null;

  @override
  String toString() => statusCode == null
      ? 'Failed to fetch${cause == null ? '' : ': $cause'}'
      : 'Voice service error: $statusCode - $body';
}

String? _str(Object? value) {
  if (value == null) return null;
  final s = value.toString();
  return s.isEmpty ? null : s;
}
