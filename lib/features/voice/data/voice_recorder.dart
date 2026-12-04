import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart';

import 'voice_capture.dart';

class VoiceMicDeniedException implements Exception {
  const VoiceMicDeniedException();
}

/// Một lượt ghi âm đang chạy (giống `EdgeAudioRecorderHandle` trên web).
abstract interface class VoiceCaptureHandle {
  /// Dừng ghi và gửi đoạn đã thu (nếu có).
  void stopAndSubmit();

  /// Hủy hoàn toàn, không gửi.
  void cancel();

  /// Hoàn tất khi có WAV hoặc hết giờ / bị hủy.
  Future<CaptureResult> get result;
}

abstract interface class VoiceRecorder {
  /// Xin quyền micro rồi bắt đầu nghe. Ném [VoiceMicDeniedException] nếu bị
  /// từ chối.
  Future<VoiceCaptureHandle> start({
    VadConfig config = const VadConfig(),
    void Function()? onSpeechDetected,
  });
}

/// Ghi PCM16 16kHz mono qua package `record`, chạy VAD giống web rồi đóng WAV.
class MicVoiceRecorder implements VoiceRecorder {
  @override
  Future<VoiceCaptureHandle> start({
    VadConfig config = const VadConfig(),
    void Function()? onSpeechDetected,
  }) async {
    final recorder = AudioRecorder();
    try {
      if (!await recorder.hasPermission()) {
        throw const VoiceMicDeniedException();
      }
      final stream = await recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: kVoiceSampleRate,
          numChannels: 1,
          echoCancel: true,
          noiseSuppress: true,
          autoGain: true,
        ),
      );
      return _MicCaptureHandle(
        recorder,
        stream,
        VoiceActivityDetector(
          config: config,
          onSpeechDetected: onSpeechDetected,
        ),
        config,
      );
    } catch (_) {
      unawaited(recorder.dispose());
      rethrow;
    }
  }
}

class _MicCaptureHandle implements VoiceCaptureHandle {
  _MicCaptureHandle(
    this._recorder,
    Stream<Uint8List> stream,
    this._vad,
    VadConfig config,
  ) {
    _subscription = stream.listen(
      (bytes) {
        if (bytes.isNotEmpty) _receivedAudio = true;
        final end = _vad.addPcmBytes(bytes);
        if (end != null) _finish(end);
      },
      onError: (Object _) => _finish(CaptureEndReason.manual),
      onDone: () => _finish(CaptureEndReason.manual),
    );
    // VAD đếm thời gian theo số mẫu nhận được. Nếu micro không đẩy mẫu nào
    // (hoặc đẩy chậm) thì vẫn phải tự dừng theo đồng hồ thật, không treo
    // ở trạng thái "Đang nghe".
    _noSpeechTimer = Timer(
      Duration(milliseconds: config.noSpeechTimeoutMs + 500),
      () {
        if (!_receivedAudio) {
          _finish(CaptureEndReason.noAudio);
        } else if (!_vad.hasSpeech) {
          _finish(CaptureEndReason.noSpeech);
        }
      },
    );
    _hardStopTimer = Timer(
      Duration(
        milliseconds: config.noSpeechTimeoutMs + config.maxDurationMs + 1000,
      ),
      () => _finish(CaptureEndReason.manual),
    );
  }

  bool _receivedAudio = false;
  late final Timer _noSpeechTimer;
  late final Timer _hardStopTimer;

  final AudioRecorder _recorder;
  final VoiceActivityDetector _vad;
  late final StreamSubscription<Uint8List> _subscription;
  final _completer = Completer<CaptureResult>();

  @override
  Future<CaptureResult> get result => _completer.future;

  @override
  void stopAndSubmit() => _finish(CaptureEndReason.manual);

  @override
  void cancel() => _finish(CaptureEndReason.cancelled);

  void _finish(CaptureEndReason reason) {
    if (_completer.isCompleted) return;
    _noSpeechTimer.cancel();
    _hardStopTimer.cancel();
    _completer.complete(
      reason == CaptureEndReason.noAudio
          ? const CaptureResult(reason: CaptureEndReason.noAudio)
          : _vad.finish(reason),
    );
    unawaited(_release());
  }

  Future<void> _release() async {
    await _subscription.cancel();
    try {
      await _recorder.stop();
    } catch (_) {}
    await _recorder.dispose();
  }
}

final voiceRecorderProvider = Provider<VoiceRecorder>(
  (ref) => MicVoiceRecorder(),
);
