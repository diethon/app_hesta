/// Xử lý văn bản cho trợ lý giọng nói, port 1-1 từ web
/// (`frontend_hesta/src/components/ui/VoiceAssistant.tsx`).
library;

import 'voice_models.dart';

/// Lệnh mẫu mặc định khi voice-service chưa trả gợi ý theo nhà.
const kDefaultVoiceQuickCommands = [
  'Bật đèn phòng khách',
  'Bật kịch bản chào buổi sáng',
  'Đặt điều hòa 26 độ',
  'Nhà đang bật những thiết bị nào',
  'Ở nhà mình có những kịch bản nào',
  'Tắt tất cả đèn',
];

const kVoiceNoSpeechMessage =
    'Không nhận ra giọng nói. Vui lòng bấm mic và thử lại.';
const kVoiceNoAudioMessage =
    'Không nhận được âm thanh từ micro. Trên máy ảo Android: Extended controls '
    '(⋯) → Microphone → bật "Virtual microphone uses host audio input".';
const kVoiceMicDeniedMessage =
    'Micro bị chặn. Vui lòng cấp quyền micro cho Hesta trong Cài đặt của máy.';

/// Tiền tố đánh dấu file MP3 dự phòng đóng gói trong app (assets/audio).
const kVoiceAssetPrefix = 'asset:';

// Ranh giới từ Unicode: không dùng \b vì \b chỉ hiểu ASCII, sẽ cắt sai giữa
// ký tự có dấu tiếng Việt và chữ cái kế tiếp.
const _b = r'(?<![\p{L}\p{N}_])';
const _e = r'(?![\p{L}\p{N}_])';
const _sceneMisheard =
    r'(?:kết\s+bạn|kết\s+bài|kịch\s+bài|kích\s+bài|kết\s+bản|kích\s+bản|kịch\s+bảng|kết\s+bảng|kích\s+bảng|kịch\s+bạn|kịch\s+bãn|kịp\s+bản)';

RegExp _re(String pattern) =>
    RegExp(pattern, caseSensitive: false, unicode: true);

final List<(RegExp, String Function(Match))> _polishRules = [
  (
    _re(
      '$_b(bật|mở|chạy|kích\\s+hoạt|thực\\s+thi|áp\\s+dụng|chuyển\\s+sang|đổi\\s+sang|tắt|dừng|hủy|ngưng|thoát|đóng)'
      '((?:\\s+(?:dùm|giùm|hộ|giúp|cho|tôi|mình|anh|em|chị|cái))*)\\s+$_sceneMisheard$_e',
    ),
    (m) => '${m[1]}${m[2] ?? ''} kịch bản',
  ),
  (
    _re(
      '$_b(có\\s+mấy|có\\s+những|có\\s+bao\\s+nhiêu|danh\\s+sách|liệt\\s+kê|xem\\s+các|các)\\s+$_sceneMisheard$_e',
    ),
    (m) => '${m[1]} kịch bản',
  ),
  (
    _re(
      '$_b(?:kịch\\s+bảng|kích\\s+bản|kết\\s+bảng|kích\\s+bảng|kịp\\s+bản|kịch\\s+bài|kích\\s+bài|kết\\s+bản|kịch\\s+bãn)$_e',
    ),
    (_) => 'kịch bản',
  ),
  (
    _re(
      '$_b(?:tắc|bắt|đắt|bắc)\\s+(đèn|quạt|điều\\s+hòa|máy\\s+lạnh|tivi|ti\\s+vi|tv|rèm|cổng|máy\\s+bơm|kịch\\s+bản|tất\\s+cả|toàn\\s+bộ|cả\\s+nhà)$_e',
    ),
    (m) => 'tắt ${m[1]}',
  ),
  (
    _re(
      '$_b(phòng\\s+ngủ|phòng|đèn\\s+ngủ|đèn)\\s+(?:mắt\\s+tơ|mát\\s+tơ|mác\\s+tơ|ma\\s+tơ|mất\\s+tơ|mết\\s+tơ|mắc\\s+tơ|bác\\s+tơ|mặt\\s+tơ)$_e',
    ),
    (m) => '${m[1]} master',
  ),
  (_re('${_b}cửa\\s+cuống$_e'), (_) => 'cửa cuốn'),
  (_re('$_bđèn\\s+(?:lét|lết|lép)$_e'), (_) => 'đèn LED'),
  (_re('${_b}chế\\s+đồ$_e'), (_) => 'chế độ'),
];

/// Sửa các lỗi nghe nhầm phổ biến của STT tiếng Việt (giống web).
String polishVoiceTranscript(String raw) {
  if (raw.isEmpty) return raw;
  var cleaned = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  for (final (pattern, replace) in _polishRules) {
    cleaned = cleaned.replaceAllMapped(pattern, replace);
  }
  return cleaned;
}

/// Câu thông báo thân thiện cho lỗi gọi voice-service (giống web).
String formatVoiceNetworkError(Object? error) {
  if (error is VoiceServiceException) {
    final code = error.statusCode;
    if (code == null) {
      return 'Không thể kết nối tới trợ lý giọng nói. Vui lòng kiểm tra thiết bị trung tâm.';
    }
    if (code == 401 || code == 403) {
      return 'Phiên đăng nhập đã hết hạn hoặc bạn không có quyền sử dụng trợ lý giọng nói.';
    }
    if (code == 502 || code == 503 || code == 504) {
      return 'Trợ lý giọng nói đang tạm thời ngoại tuyến hoặc khởi động lại. Vui lòng thử lại sau giây lát.';
    }
    if (code == 500) {
      return 'Trợ lý giọng nói gặp lỗi xử lý nội bộ. Vui lòng thử lại sau giây lát.';
    }
    return error.toString();
  }
  final raw = (error?.toString() ?? '').trim();
  final lower = raw.toLowerCase();
  if (raw.isEmpty ||
      lower.contains('failed to fetch') ||
      lower.contains('networkerror') ||
      lower.contains('load failed') ||
      lower.contains('aborted') ||
      lower.contains('timeout')) {
    return 'Không thể kết nối tới trợ lý giọng nói. Vui lòng kiểm tra thiết bị trung tâm.';
  }
  return raw;
}

/// File MP3 dự phòng trong app, phát được cả khi voice-service offline.
/// Trả về `asset:audio/<file>.mp3` hoặc `null` (giống
/// `getLocalFallbackAudioUrl` trên web).
String? localFallbackAudio(String? errorCode, String? message) {
  final code = (errorCode ?? '').toUpperCase();
  final msg = (message ?? '').toLowerCase();

  String asset(String name) => '${kVoiceAssetPrefix}audio/$name.mp3';

  if (code == 'CONNECTION_ERROR' ||
      msg.contains('không thể kết nối tới trợ lý') ||
      msg.contains('failed to fetch')) {
    return asset('voice-offline');
  }
  if (code == 'INTENT_NOT_FOUND' ||
      msg.contains('không hiểu') ||
      msg.contains('chưa hiểu')) {
    return asset('voice-unknown');
  }
  if (code == 'ACCESS_DENIED' ||
      code == 'UNAUTHORIZED' ||
      msg.contains('không có quyền')) {
    return asset('voice-denied');
  }
  if (code == 'DEVICE_OFFLINE' ||
      code == 'GATEWAY_DISCONNECTED' ||
      code == 'TIMEOUT' ||
      msg.contains('ngoại tuyến') ||
      msg.contains('không phản hồi') ||
      msg.contains('chưa kết nối')) {
    return asset('voice-device-offline');
  }
  if (code == 'SCENE_NOT_FOUND' || msg.contains('không tìm thấy')) {
    return asset('voice-not-found');
  }
  return null;
}

final _ttsStripChars = RegExp(
  r'[✅⚠️❌⚡📝🔒🔓💡🔌🌀❄️☀️🌡️🔊🔇*_`~#]',
  unicode: true,
);

/// Bỏ emoji/markdown trước khi đọc (giống web).
String cleanTtsMessage(String text) =>
    text.replaceAll(_ttsStripChars, '').trim();
