import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/voice_text.dart';

enum SpeakOutcome { completed, failed, stopped }

/// Phát câu trả lời của trợ lý. Nguồn có thể là data URI (base64 từ
/// voice-service), URL `/api/voice/tts`, hoặc `asset:audio/...mp3` dự phòng.
abstract interface class VoiceSpeaker {
  Future<SpeakOutcome> play(String source);

  Future<void> stop();

  Future<void> dispose();
}

class AudioPlayersVoiceSpeaker implements VoiceSpeaker {
  AudioPlayersVoiceSpeaker() : _player = AudioPlayer(playerId: 'hesta-voice');

  final AudioPlayer _player;
  Completer<SpeakOutcome>? _pending;
  StreamSubscription<void>? _completeSub;
  int _fileSeq = 0;

  // Phát ra loa ngoài kể cả ngay sau khi micro vừa dùng phiên ghi âm (iOS).
  static final _audioContext = AudioContextConfig(
    route: AudioContextConfigRoute.speaker,
    focus: AudioContextConfigFocus.gain,
    respectSilence: false,
  ).build();

  @override
  Future<SpeakOutcome> play(String source) async {
    await stop();
    final pending = Completer<SpeakOutcome>();
    _pending = pending;
    try {
      await _player.setAudioContext(_audioContext);
      await _player.setReleaseMode(ReleaseMode.stop);
      await _player.setVolume(1);
      _completeSub = _player.onPlayerComplete.listen((_) {
        _settle(pending, SpeakOutcome.completed);
      });
      final resolved = await _toSource(source);
      if (pending.isCompleted) return await pending.future;
      await _player.play(resolved);
    } catch (_) {
      _settle(pending, SpeakOutcome.failed);
    }
    return pending.future;
  }

  void _settle(Completer<SpeakOutcome> c, SpeakOutcome outcome) {
    if (!c.isCompleted) c.complete(outcome);
    if (identical(_pending, c)) {
      _pending = null;
      unawaited(_completeSub?.cancel());
      _completeSub = null;
    }
  }

  Future<Source> _toSource(String source) async {
    if (source.startsWith(kVoiceAssetPrefix)) {
      return AssetSource(source.substring(kVoiceAssetPrefix.length));
    }
    if (source.startsWith('data:')) {
      // BytesSource không chạy trên iOS → ghi ra file tạm rồi phát.
      final comma = source.indexOf(',');
      final bytes = base64Decode(source.substring(comma + 1));
      final ext = source.contains('audio/wav') ? 'wav' : 'mp3';
      final dir = await getTemporaryDirectory();
      _fileSeq = (_fileSeq + 1) % 4;
      final file = File('${dir.path}/hesta_voice_reply_$_fileSeq.$ext');
      await file.writeAsBytes(bytes, flush: true);
      return DeviceFileSource(file.path);
    }
    return UrlSource(source);
  }

  @override
  Future<void> stop() async {
    final pending = _pending;
    if (pending != null) _settle(pending, SpeakOutcome.stopped);
    try {
      await _player.stop();
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    await stop();
    await _player.dispose();
  }
}

final voiceSpeakerProvider = Provider<VoiceSpeaker>((ref) {
  final speaker = AudioPlayersVoiceSpeaker();
  ref.onDispose(speaker.dispose);
  return speaker;
});
