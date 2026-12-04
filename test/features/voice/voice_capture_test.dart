import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:syna/features/voice/data/voice_capture.dart';

/// Tạo `ms` mili-giây tín hiệu sin biên độ [amp] (0..1) ở 16kHz.
Int16List tone(int ms, double amp) {
  final n = kVoiceSampleRate * ms ~/ 1000;
  return Int16List.fromList([
    for (var i = 0; i < n; i++)
      (math.sin(2 * math.pi * 440 * i / kVoiceSampleRate) * amp * 32767)
          .round(),
  ]);
}

void main() {
  test('encodeWav16k ghi header RIFF/PCM16 mono 16kHz', () {
    final wav = encodeWav16k(Int16List.fromList([0, 1, -1, 32767]));
    final view = ByteData.sublistView(wav);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(view.getUint16(22, Endian.little), 1); // mono
    expect(view.getUint32(24, Endian.little), 16000);
    expect(view.getUint16(34, Endian.little), 16);
    expect(view.getUint32(40, Endian.little), 8);
    expect(view.getInt16(50, Endian.little), 32767);
    expect(wav.length, 44 + 8);
  });

  test('tự chốt câu sau ~700ms im lặng, giữ preroll đầu câu', () {
    var detected = 0;
    final vad = VoiceActivityDetector(onSpeechDetected: () => detected++);
    expect(vad.addSamples(tone(500, 0.002)), isNull); // nhiễu nền
    expect(vad.addSamples(tone(1200, 0.3)), isNull); // đang nói
    expect(detected, 1);
    final end = vad.addSamples(tone(1000, 0.002)); // im lặng
    expect(end, CaptureEndReason.speech);

    final result = vad.finish(end!);
    expect(result.wavBytes, isNotNull);
    // Có preroll (~350ms) + lời nói + phần im lặng trước khi chốt.
    expect(result.durationMs, greaterThan(1500));
    expect(result.durationMs, lessThan(2600));
  });

  test('không nói gì trong 5.5s thì báo noSpeech', () {
    final vad = VoiceActivityDetector();
    final end = vad.addSamples(tone(6000, 0.002));
    expect(end, CaptureEndReason.noSpeech);
    final result = vad.finish(end!);
    expect(result.reason, CaptureEndReason.noSpeech);
    expect(result.wavBytes, isNull);
  });

  test('câu dài quá 10s thì tự chốt', () {
    final vad = VoiceActivityDetector();
    expect(vad.addSamples(tone(11000, 0.3)), CaptureEndReason.speech);
  });

  test('bấm dừng tay: gửi phần đã nói, hủy thì không gửi', () {
    final vad = VoiceActivityDetector()..addSamples(tone(600, 0.3));
    final manual = vad.finish(CaptureEndReason.manual);
    expect(manual.reason, CaptureEndReason.manual);
    expect(manual.wavBytes, isNotNull);

    final cancelled = (VoiceActivityDetector()..addSamples(tone(600, 0.3)))
        .finish(CaptureEndReason.cancelled);
    expect(cancelled.wavBytes, isNull);
  });

  test('đoạn quá ngắn (<150ms) bị bỏ', () {
    final vad = VoiceActivityDetector()..addSamples(tone(90, 0.3));
    expect(vad.finish(CaptureEndReason.manual).wavBytes, isNull);
  });

  test('addPcmBytes đọc PCM16 little-endian từ micro', () {
    final samples = tone(400, 0.3);
    final vad = VoiceActivityDetector()
      ..addPcmBytes(samples.buffer.asUint8List());
    expect(vad.hasSpeech, isTrue);
  });
}
