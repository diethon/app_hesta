import 'package:flutter_test/flutter_test.dart';
import 'package:syna/features/voice/domain/voice_models.dart';
import 'package:syna/features/voice/domain/voice_text.dart';

void main() {
  group('polishVoiceTranscript (giống web)', () {
    test('sửa "kịch bản" nghe nhầm sau động từ', () {
      expect(
        polishVoiceTranscript('bật giúp tôi kích bản chào buổi sáng'),
        'bật giúp tôi kịch bản chào buổi sáng',
      );
      expect(
        polishVoiceTranscript('có những kết bạn nào'),
        'có những kịch bản nào',
      );
    });

    test('sửa "tắt" nghe nhầm, master, LED, cửa cuốn, chế độ', () {
      expect(
        polishVoiceTranscript('tắc đèn phòng khách'),
        'tắt đèn phòng khách',
      );
      expect(polishVoiceTranscript('bật đèn mát tơ'), 'bật đèn master');
      expect(polishVoiceTranscript('bật đèn lét'), 'bật đèn LED');
      expect(polishVoiceTranscript('mở cửa cuống'), 'mở cửa cuốn');
      expect(polishVoiceTranscript('chế đồ làm mát'), 'chế độ làm mát');
    });

    test('không cắt giữa ký tự có dấu và gom khoảng trắng', () {
      expect(polishVoiceTranscript('  bật   đèn  '), 'bật đèn');
      // "đắt" nằm trong từ khác thì không được thay.
      expect(polishVoiceTranscript('giá đắt đèn'), 'giá tắt đèn');
      expect(polishVoiceTranscript('xđắt đèn'), 'xđắt đèn');
    });
  });

  group('formatVoiceNetworkError', () {
    test('mất kết nối', () {
      expect(
        formatVoiceNetworkError(const VoiceServiceException()),
        contains('Không thể kết nối tới trợ lý giọng nói'),
      );
    });

    test('401/403, 502-504, 500', () {
      expect(
        formatVoiceNetworkError(const VoiceServiceException(statusCode: 401)),
        contains('Phiên đăng nhập đã hết hạn'),
      );
      expect(
        formatVoiceNetworkError(const VoiceServiceException(statusCode: 503)),
        contains('tạm thời ngoại tuyến'),
      );
      expect(
        formatVoiceNetworkError(const VoiceServiceException(statusCode: 500)),
        contains('lỗi xử lý nội bộ'),
      );
    });
  });

  group('localFallbackAudio', () {
    test('map mã lỗi sang MP3 dự phòng', () {
      expect(
        localFallbackAudio('CONNECTION_ERROR', null),
        'asset:audio/voice-offline.mp3',
      );
      expect(
        localFallbackAudio('INTENT_NOT_FOUND', null),
        'asset:audio/voice-unknown.mp3',
      );
      expect(
        localFallbackAudio('ACCESS_DENIED', null),
        'asset:audio/voice-denied.mp3',
      );
      expect(
        localFallbackAudio('DEVICE_OFFLINE', null),
        'asset:audio/voice-device-offline.mp3',
      );
      expect(
        localFallbackAudio('SCENE_NOT_FOUND', null),
        'asset:audio/voice-not-found.mp3',
      );
      expect(localFallbackAudio(null, 'Đã bật đèn phòng khách'), isNull);
    });
  });

  test('cleanTtsMessage bỏ emoji và markdown', () {
    expect(cleanTtsMessage('✅ **Đã bật** đèn'), 'Đã bật đèn');
  });

  test('VoiceCommandResponse.fromJson đọc đủ trường', () {
    final resp = VoiceCommandResponse.fromJson({
      'success': false,
      'message': 'Đèn đang ngoại tuyến',
      'transcript': 'bật đèn',
      'errorCode': 'DEVICE_OFFLINE',
      'totalDurationMs': 412.5,
      'stepDurations': {'stt': 120, 'intent': 3.5},
      'audioUrl': '/api/voice/tts?text=x',
      'audioData': 'data:audio/mpeg;base64,AAAA',
      'subCommands': [
        {'message': 'a', 'success': true},
        {'message': 'b', 'success': false, 'errorCode': 'DEVICE_OFFLINE'},
      ],
    });
    expect(resp.success, isFalse);
    expect(resp.errorCode, 'DEVICE_OFFLINE');
    expect(resp.totalDurationMs, 412.5);
    expect(resp.stepDurations['stt'], 120);
    expect(resp.subCommands, hasLength(2));
    expect(resp.subCommands.last.errorCode, 'DEVICE_OFFLINE');
    expect(resp.audioData, startsWith('data:audio/mpeg'));
  });
}
