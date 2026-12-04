/// Ghi âm WAV 16kHz mono PCM16 có tự chốt câu khi im lặng (VAD) + preroll giữ
/// âm đầu câu. Port thuật toán từ web
/// (`frontend_hesta/src/services/webAudioRecorder.ts`) để hành vi giống nhau.
library;

import 'dart:math' as math;
import 'dart:typed_data';

const kVoiceSampleRate = 16000;

/// Khung xử lý ~85ms: cùng độ dài khung `ScriptProcessor(4096)` @48kHz của web,
/// để ngưỡng hiệu chỉnh / im lặng hoạt động y hệt.
const _frameSamples = 1365;
const _frameMs = _frameSamples * 1000 / kVoiceSampleRate;

enum CaptureEndReason {
  speech,
  manual,
  noSpeech,

  /// Micro không trả về mẫu âm thanh nào (VD máy ảo chưa bật mic của máy tính).
  noAudio,
  cancelled,
}

class VadConfig {
  const VadConfig({
    this.maxSilenceMs = 700,
    this.noSpeechTimeoutMs = 5500,
    this.maxDurationMs = 10000,
    this.prerollMs = 350,
  });

  /// Im lặng (ms) sau khi nói xong để tự chốt câu.
  final int maxSilenceMs;

  /// Chờ tối đa (ms) nếu người dùng chưa bắt đầu nói.
  final int noSpeechTimeoutMs;

  /// Thời lượng tối đa (ms) cho một câu lệnh.
  final int maxDurationMs;

  /// Bộ đệm giữ trước khi phát hiện tiếng nói (ms).
  final int prerollMs;
}

class CaptureResult {
  const CaptureResult({
    required this.reason,
    this.wavBytes,
    this.durationMs = 0,
  });

  final Uint8List? wavBytes;
  final CaptureEndReason reason;
  final int durationMs;
}

/// Bộ phát hiện tiếng nói thuần Dart (không phụ thuộc micro) — dễ test.
class VoiceActivityDetector {
  VoiceActivityDetector({
    this.config = const VadConfig(),
    this.onSpeechDetected,
  }) : _maxPrerollFrames = math.max(1, (config.prerollMs / _frameMs).ceil());

  final VadConfig config;
  final void Function()? onSpeechDetected;
  final int _maxPrerollFrames;

  final _pending = <int>[];
  final _preroll = <Int16List>[];
  final _speech = <Int16List>[];
  double _calibrationSum = 0;
  int _calibrationCount = 0;
  double _threshold = 0.018;
  bool _hasSpeech = false;
  double _speechMs = 0;
  double _silenceMs = 0;
  double _elapsedMs = 0;
  CaptureEndReason? _autoEnd;

  bool get hasSpeech => _hasSpeech;

  /// Lý do tự chốt (im lặng / quá dài / không nói), `null` nếu còn đang nghe.
  CaptureEndReason? get autoEnd => _autoEnd;

  /// Nạp mẫu PCM16. Trả về lý do khi detector tự chốt.
  CaptureEndReason? addSamples(Int16List samples) {
    if (_autoEnd != null) return _autoEnd;
    _pending.addAll(samples);
    while (_pending.length >= _frameSamples && _autoEnd == null) {
      final frame = Int16List.fromList(_pending.sublist(0, _frameSamples));
      _pending.removeRange(0, _frameSamples);
      _processFrame(frame);
    }
    return _autoEnd;
  }

  /// Nạp bytes PCM16 little-endian từ micro.
  CaptureEndReason? addPcmBytes(Uint8List bytes) {
    final even = bytes.length - bytes.length % 2;
    final data = ByteData.sublistView(bytes, 0, even);
    final samples = Int16List(even ~/ 2);
    for (var i = 0; i < samples.length; i++) {
      samples[i] = data.getInt16(i * 2, Endian.little);
    }
    return addSamples(samples);
  }

  void _processFrame(Int16List frame) {
    final rms = computeRms(frame);
    _elapsedMs += _frameMs;

    // Hiệu chỉnh sàn nhiễu phòng trong ~2 khung đầu (khi chưa có tiếng lớn).
    if (!_hasSpeech && _calibrationCount < 2 && rms < 0.03) {
      _calibrationSum += rms;
      _calibrationCount += 1;
      final noiseFloor = _calibrationSum / _calibrationCount;
      _threshold = math.min(0.05, math.max(0.014, noiseFloor * 2.5));
    }

    if (!_hasSpeech) {
      _preroll.add(frame);
      if (_preroll.length > _maxPrerollFrames) _preroll.removeAt(0);
      if (rms >= _threshold) {
        _hasSpeech = true;
        _speech.addAll(_preroll);
        _preroll.clear();
        _speechMs = _frameMs;
        _silenceMs = 0;
        onSpeechDetected?.call();
      } else if (_elapsedMs >= config.noSpeechTimeoutMs) {
        _autoEnd = CaptureEndReason.noSpeech;
      }
      return;
    }

    _speech.add(frame);
    _speechMs += _frameMs;
    if (rms >= _threshold * 0.75) {
      _silenceMs = 0;
    } else {
      _silenceMs += _frameMs;
    }
    if ((_silenceMs >= config.maxSilenceMs && _speechMs >= 250) ||
        _speechMs >= config.maxDurationMs) {
      _autoEnd = CaptureEndReason.speech;
    }
  }

  /// Chốt kết quả. `manual` = người dùng bấm dừng (gửi cả khi chưa đủ to).
  CaptureResult finish(CaptureEndReason reason) {
    if (reason == CaptureEndReason.cancelled) {
      return const CaptureResult(reason: CaptureEndReason.cancelled);
    }
    final frames = _hasSpeech
        ? _speech
        : reason == CaptureEndReason.manual
        ? _preroll
        : const <Int16List>[];
    if (frames.isEmpty || (reason != CaptureEndReason.manual && !_hasSpeech)) {
      return const CaptureResult(reason: CaptureEndReason.noSpeech);
    }
    final total = frames.fold<int>(0, (n, f) => n + f.length);
    final pcm = Int16List(total);
    var offset = 0;
    for (final f in frames) {
      pcm.setAll(offset, f);
      offset += f.length;
    }
    if (pcm.length < kVoiceSampleRate * 0.15) {
      return const CaptureResult(reason: CaptureEndReason.noSpeech);
    }
    return CaptureResult(
      reason: reason,
      wavBytes: encodeWav16k(pcm),
      durationMs: (pcm.length / kVoiceSampleRate * 1000).round(),
    );
  }
}

/// RMS chuẩn hoá về [0, 1] như Float32 của Web Audio.
double computeRms(Int16List samples) {
  if (samples.isEmpty) return 0;
  var sum = 0.0;
  for (final s in samples) {
    final v = s / 32768.0;
    sum += v * v;
  }
  return math.sqrt(sum / samples.length);
}

/// Đóng gói PCM16 mono 16kHz thành file WAV (header RIFF 44 byte).
Uint8List encodeWav16k(Int16List pcm) {
  final dataSize = pcm.length * 2;
  final bytes = ByteData(44 + dataSize);
  void writeStr(int pos, String s) {
    for (var i = 0; i < s.length; i++) {
      bytes.setUint8(pos + i, s.codeUnitAt(i));
    }
  }

  writeStr(0, 'RIFF');
  bytes.setUint32(4, 36 + dataSize, Endian.little);
  writeStr(8, 'WAVE');
  writeStr(12, 'fmt ');
  bytes.setUint32(16, 16, Endian.little); // PCM chunk size
  bytes.setUint16(20, 1, Endian.little); // PCM format
  bytes.setUint16(22, 1, Endian.little); // mono
  bytes.setUint32(24, kVoiceSampleRate, Endian.little);
  bytes.setUint32(28, kVoiceSampleRate * 2, Endian.little); // byte rate
  bytes.setUint16(32, 2, Endian.little); // block align
  bytes.setUint16(34, 16, Endian.little); // bits per sample
  writeStr(36, 'data');
  bytes.setUint32(40, dataSize, Endian.little);
  for (var i = 0; i < pcm.length; i++) {
    bytes.setInt16(44 + i * 2, pcm[i], Endian.little);
  }
  return bytes.buffer.asUint8List();
}
