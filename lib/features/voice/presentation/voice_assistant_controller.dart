import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/config/providers.dart';
import '../data/voice_api.dart';
import '../data/voice_capture.dart';
import '../data/voice_recorder.dart';
import '../data/voice_speaker.dart';
import '../domain/voice_models.dart';
import '../domain/voice_text.dart';

const _ttsPrefKey = 'hesta_voice_tts';
const _historyLimit = 8;

class VoiceAssistantState {
  const VoiceAssistantState({
    this.phase = VoicePhase.idle,
    this.transcript = '',
    this.result,
    this.serviceOnline,
    this.quickCommands = kDefaultVoiceQuickCommands,
    this.history = const [],
    this.ttsEnabled = true,
    this.isSpeaking = false,
  });

  final VoicePhase phase;
  final String transcript;
  final VoiceResult? result;

  /// `null` = chưa kiểm tra xong.
  final bool? serviceOnline;
  final List<String> quickCommands;
  final List<VoiceResult> history;
  final bool ttsEnabled;
  final bool isSpeaking;

  VoiceAssistantState copyWith({
    VoicePhase? phase,
    String? transcript,
    VoiceResult? Function()? result,
    bool? Function()? serviceOnline,
    List<String>? quickCommands,
    List<VoiceResult>? history,
    bool? ttsEnabled,
    bool? isSpeaking,
  }) {
    return VoiceAssistantState(
      phase: phase ?? this.phase,
      transcript: transcript ?? this.transcript,
      result: result != null ? result() : this.result,
      serviceOnline: serviceOnline != null
          ? serviceOnline()
          : this.serviceOnline,
      quickCommands: quickCommands ?? this.quickCommands,
      history: history ?? this.history,
      ttsEnabled: ttsEnabled ?? this.ttsEnabled,
      isSpeaking: isSpeaking ?? this.isSpeaking,
    );
  }
}

/// Logic trợ lý giọng nói, port từ `VoiceAssistantButton` trên web: cùng
/// endpoint, cùng VAD, cùng chuỗi phát âm thanh (server → MP3 dự phòng).
class VoiceAssistantController extends StateNotifier<VoiceAssistantState> {
  VoiceAssistantController({
    required VoiceApi api,
    required VoiceRecorder recorder,
    required VoiceSpeaker speaker,
    SharedPreferences? prefs,
    this.autoIdleDelay = const Duration(seconds: 5),
    this.speakWatchdog = const Duration(seconds: 10),
  }) : _api = api,
       _recorder = recorder,
       _speaker = speaker,
       _prefs = prefs,
       super(
         VoiceAssistantState(ttsEnabled: prefs?.getBool(_ttsPrefKey) ?? true),
       );

  final VoiceApi _api;
  final VoiceRecorder _recorder;
  final VoiceSpeaker _speaker;
  final SharedPreferences? _prefs;
  final Duration autoIdleDelay;
  final Duration speakWatchdog;

  String _homeId = '';
  String? _userId;
  VoiceCaptureHandle? _capture;
  Timer? _autoIdleTimer;
  Timer? _watchdog;
  int _requestId = 0;
  int _speakId = 0;

  /// Mở sheet: reset, kiểm tra voice-service và nạp lệnh mẫu theo nhà.
  Future<void> open({required String homeId, String? userId}) async {
    _homeId = homeId;
    _userId = userId;
    state = state.copyWith(
      phase: VoicePhase.idle,
      transcript: '',
      result: () => null,
    );
    final health = _api.checkHealth();
    final suggestions = _api.suggestions(homeId);
    final ok = await health;
    if (!mounted) return;
    state = state.copyWith(serviceOnline: () => ok);
    final items = await suggestions;
    if (!mounted || items.isEmpty) return;
    state = state.copyWith(quickCommands: items);
  }

  /// Đóng sheet: hủy ghi âm, request đang chờ và âm thanh đang phát.
  void close() {
    _requestId++;
    _capture?.cancel();
    _capture = null;
    _autoIdleTimer?.cancel();
    _autoIdleTimer = null;
    unawaited(_stopAllAudio());
    state = state.copyWith(
      phase: VoicePhase.idle,
      transcript: '',
      result: () => null,
    );
  }

  /// Bắt đầu nghe: ghi WAV 16kHz trên máy → voice-service nhận dạng (Edge AI).
  Future<void> startListening() async {
    await _stopAllAudio();
    _capture?.cancel();
    _capture = null;
    _autoIdleTimer?.cancel();
    state = state.copyWith(result: () => null);

    final captureReqId = _requestId;
    try {
      final handle = await _recorder.start(
        config: const VadConfig(
          maxSilenceMs: 700,
          noSpeechTimeoutMs: 5500,
          maxDurationMs: 10000,
          prerollMs: 350,
        ),
      );
      if (!mounted || _requestId != captureReqId) {
        handle.cancel();
        return;
      }
      _capture = handle;
      state = state.copyWith(phase: VoicePhase.listening, transcript: '');

      final capture = await handle.result;
      if (identical(_capture, handle)) _capture = null;
      if (!mounted ||
          capture.reason == CaptureEndReason.cancelled ||
          _requestId != captureReqId) {
        return;
      }
      if (capture.reason == CaptureEndReason.noAudio) {
        _showLocalError(kVoiceNoAudioMessage);
        return;
      }
      final wav = capture.wavBytes;
      if (wav == null || capture.reason == CaptureEndReason.noSpeech) {
        _showLocalError(kVoiceNoSpeechMessage);
        return;
      }
      await _sendAudio(wav);
    } on VoiceMicDeniedException {
      _capture = null;
      _showLocalError(kVoiceMicDeniedMessage);
    } catch (e) {
      _capture = null;
      _showLocalError('Không thể mở micro: $e');
    }
  }

  /// Dừng nghe: chốt và gửi ngay đoạn đã nói.
  void stopListening() => _capture?.stopAndSubmit();

  /// Gửi lệnh dạng text (lệnh mẫu, chạy lại từ lịch sử).
  Future<void> sendCommand(String text) async {
    final clean = polishVoiceTranscript(text);
    if (clean.isEmpty) return;
    final reqId = ++_requestId;
    _capture?.cancel();
    _capture = null;
    _autoIdleTimer?.cancel();
    state = state.copyWith(phase: VoicePhase.processing, transcript: clean);
    try {
      final resp = await _api.processText(
        text: clean,
        homeId: _homeId,
        userId: _userId,
      );
      _applySuccess(resp, clean, reqId);
    } catch (e) {
      _applyError(e, clean, reqId);
    }
  }

  Future<void> _sendAudio(Uint8List wav) async {
    final reqId = ++_requestId;
    _autoIdleTimer?.cancel();
    state = state.copyWith(phase: VoicePhase.processing, transcript: '');
    try {
      final resp = await _api.processAudio(
        wavBytes: wav,
        homeId: _homeId,
        userId: _userId,
      );
      _applySuccess(resp, '', reqId);
    } catch (e) {
      _applyError(e, '', reqId);
    }
  }

  void _applySuccess(VoiceCommandResponse resp, String fallback, int reqId) {
    if (!mounted || _requestId != reqId) return;
    final transcript = polishVoiceTranscript(
      resp.transcript.isNotEmpty ? resp.transcript : fallback,
    );
    final audioUrl = resp.audioUrl;
    final payload =
        resp.audioData ?? (audioUrl == null ? null : _api.resolve(audioUrl));
    final result = VoiceResult(
      success: resp.success,
      message: resp.message,
      transcript: transcript,
      durationMs: resp.totalDurationMs,
      errorCode: resp.errorCode,
      status: resp.status,
      subCommands: resp.subCommands,
      audioPayload: payload,
    );
    state = state.copyWith(
      transcript: transcript.isNotEmpty ? transcript : null,
      serviceOnline: () => true,
      result: () => result,
      phase: resp.success ? VoicePhase.success : VoicePhase.error,
      history: transcript.isNotEmpty ? _pushHistory(result) : null,
    );
    if (resp.message.isNotEmpty) {
      unawaited(speak(resp.message, payload, resp.errorCode));
    }
    _autoIdleTimer = Timer(autoIdleDelay, () {
      if (!mounted || _requestId != reqId) return;
      if (state.phase == VoicePhase.success ||
          state.phase == VoicePhase.error) {
        state = state.copyWith(phase: VoicePhase.idle);
      }
    });
  }

  void _applyError(Object error, String fallback, int reqId) {
    if (!mounted || _requestId != reqId) return;
    final code = error is VoiceServiceException ? error.statusCode : null;
    // 4xx/500 = tới được server; còn lại coi như mất kết nối (giống web).
    final reachable = code != null && (code == 500 || code ~/ 100 == 4);
    final message = formatVoiceNetworkError(error);
    final errCode = reachable ? 'INTERNAL_ERROR' : 'CONNECTION_ERROR';
    final audio = reachable
        ? localFallbackAudio('INTENT_NOT_FOUND', message)
        : localFallbackAudio('CONNECTION_ERROR', message);
    final result = VoiceResult(
      success: false,
      message: message,
      transcript: fallback,
      errorCode: errCode,
      status: 'ERROR',
      audioPayload: audio,
    );
    state = state.copyWith(
      serviceOnline: reachable ? null : () => false,
      result: () => result,
      phase: VoicePhase.error,
      history: fallback.isNotEmpty ? _pushHistory(result) : null,
    );
    unawaited(speak(message, audio, errCode));
  }

  void _showLocalError(String message) {
    if (!mounted) return;
    state = state.copyWith(
      phase: VoicePhase.error,
      result: () =>
          VoiceResult(success: false, message: message, transcript: ''),
    );
  }

  List<VoiceResult> _pushHistory(VoiceResult item) => [
    item,
    ...state.history.where((h) => h.transcript != item.transcript),
  ].take(_historyLimit).toList();

  void clearHistory() => state = state.copyWith(history: const []);

  Future<void> toggleTts() async {
    final next = !state.ttsEnabled;
    state = state.copyWith(ttsEnabled: next);
    await _prefs?.setBool(_ttsPrefKey, next);
    if (!next) await _stopAllAudio();
  }

  /// Nghe lại câu trả lời hiện tại.
  Future<void> replay() async {
    final result = state.result;
    if (result == null) return;
    await speak(result.message, result.audioPayload, result.errorCode);
  }

  /// Phát câu trả lời: âm thanh từ server → MP3 dự phòng trong app.
  Future<void> speak(String text, String? payload, String? errorCode) async {
    if (!state.ttsEnabled) return;
    await _stopAllAudio();
    final clean = cleanTtsMessage(text);
    if (clean.isEmpty) return;
    final staticFallback = localFallbackAudio(errorCode, clean);
    final primary = payload ?? staticFallback;
    if (primary == null) return;

    final speakId = ++_speakId;
    var source = primary;
    while (true) {
      _setSpeaking(true, speakId);
      final outcome = await _speaker.play(source);
      if (!mounted || speakId != _speakId) return;
      _setSpeaking(false, speakId);
      if (outcome == SpeakOutcome.failed &&
          staticFallback != null &&
          source != staticFallback) {
        source = staticFallback;
        continue;
      }
      return;
    }
  }

  void _setSpeaking(bool speaking, int speakId) {
    if (!mounted || speakId != _speakId) return;
    _watchdog?.cancel();
    if (speaking) {
      // Không bao giờ để UI kẹt ở trạng thái "đang đọc".
      _watchdog = Timer(speakWatchdog, () {
        if (mounted && speakId == _speakId) {
          state = state.copyWith(isSpeaking: false);
        }
      });
    }
    state = state.copyWith(isSpeaking: speaking);
  }

  Future<void> _stopAllAudio() async {
    _speakId++;
    _watchdog?.cancel();
    _watchdog = null;
    if (mounted && state.isSpeaking) {
      state = state.copyWith(isSpeaking: false);
    }
    await _speaker.stop();
  }

  @override
  void dispose() {
    _requestId++;
    _capture?.cancel();
    _autoIdleTimer?.cancel();
    _watchdog?.cancel();
    unawaited(_speaker.stop());
    super.dispose();
  }
}

final voiceAssistantControllerProvider =
    StateNotifierProvider<VoiceAssistantController, VoiceAssistantState>((ref) {
      return VoiceAssistantController(
        api: ref.watch(voiceApiProvider),
        recorder: ref.watch(voiceRecorderProvider),
        speaker: ref.watch(voiceSpeakerProvider),
        prefs: ref.watch(sharedPreferencesProvider),
      );
    });
