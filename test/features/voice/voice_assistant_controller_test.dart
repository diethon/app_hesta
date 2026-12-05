import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syna/features/voice/data/voice_api.dart';
import 'package:syna/features/voice/data/voice_capture.dart';
import 'package:syna/features/voice/data/voice_recorder.dart';
import 'package:syna/features/voice/data/voice_speaker.dart';
import 'package:syna/features/voice/domain/voice_models.dart';
import 'package:syna/features/voice/domain/voice_text.dart';
import 'package:syna/features/voice/presentation/voice_assistant_controller.dart';
import 'package:syna/features/voice/presentation/voice_assistant_sheet.dart';

class FakeVoiceApi implements VoiceApi {
  VoiceCommandResponse response = const VoiceCommandResponse(
    success: true,
    message: 'Đã bật đèn phòng khách',
    transcript: 'bật đèn phòng khách',
    totalDurationMs: 320,
    audioData: 'data:audio/mpeg;base64,AAAA',
  );
  Object? error;
  bool healthy = true;
  List<String> suggestionList = const ['Bật quạt phòng ngủ'];
  final textCalls = <({String text, String homeId, String? userId})>[];
  final audioCalls = <({int bytes, String homeId, String? userId})>[];

  @override
  String get baseUrl => 'https://voice.test';

  @override
  Future<bool> checkHealth() async => healthy;

  @override
  Future<List<String>> suggestions(String homeId, {int limit = 6}) async =>
      suggestionList;

  @override
  Future<VoiceCommandResponse> processText({
    required String text,
    required String homeId,
    String? userId,
  }) async {
    textCalls.add((text: text, homeId: homeId, userId: userId));
    if (error != null) throw error!;
    return response;
  }

  @override
  Future<VoiceCommandResponse> processAudio({
    required Uint8List wavBytes,
    required String homeId,
    String? userId,
  }) async {
    audioCalls.add((bytes: wavBytes.length, homeId: homeId, userId: userId));
    if (error != null) throw error!;
    return response;
  }

  @override
  String resolve(String path) => '$baseUrl$path';
}

class FakeHandle implements VoiceCaptureHandle {
  final completer = Completer<CaptureResult>();

  @override
  Future<CaptureResult> get result => completer.future;

  @override
  void cancel() {
    if (!completer.isCompleted) {
      completer.complete(
        const CaptureResult(reason: CaptureEndReason.cancelled),
      );
    }
  }

  @override
  void stopAndSubmit() {
    if (!completer.isCompleted) {
      completer.complete(
        CaptureResult(
          reason: CaptureEndReason.manual,
          wavBytes: encodeWav16k(Int16List(8000)),
          durationMs: 500,
        ),
      );
    }
  }
}

class FakeRecorder implements VoiceRecorder {
  FakeHandle? last;
  bool deny = false;

  @override
  Future<VoiceCaptureHandle> start({
    VadConfig config = const VadConfig(),
    void Function()? onSpeechDetected,
  }) async {
    if (deny) throw const VoiceMicDeniedException();
    return last = FakeHandle();
  }
}

class FakeSpeaker implements VoiceSpeaker {
  final played = <String>[];
  SpeakOutcome Function(String source) outcome = (_) => SpeakOutcome.completed;

  @override
  Future<SpeakOutcome> play(String source) async {
    played.add(source);
    return outcome(source);
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  late FakeVoiceApi api;
  late FakeRecorder recorder;
  late FakeSpeaker speaker;
  late VoiceAssistantController controller;

  setUp(() {
    api = FakeVoiceApi();
    recorder = FakeRecorder();
    speaker = FakeSpeaker();
    controller = VoiceAssistantController(
      api: api,
      recorder: recorder,
      speaker: speaker,
      autoIdleDelay: const Duration(milliseconds: 10),
    );
  });

  tearDown(() {
    if (controller.mounted) controller.dispose();
  });

  test('mở sheet: kiểm tra health và nạp lệnh mẫu theo nhà', () async {
    await controller.open(homeId: 'h1', userId: 'u1');
    expect(controller.state.serviceOnline, isTrue);
    expect(controller.state.quickCommands, ['Bật quạt phòng ngủ']);
  });

  test(
    'ghi âm → gửi WAV kèm homeId/userId → hiển thị và đọc kết quả',
    () async {
      await controller.open(homeId: 'h1', userId: 'u1');
      final listening = controller.startListening();
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.phase, VoicePhase.listening);

      controller.stopListening();
      await listening;

      expect(api.audioCalls.single.homeId, 'h1');
      expect(api.audioCalls.single.userId, 'u1');
      expect(api.audioCalls.single.bytes, 44 + 16000);
      expect(controller.state.phase, VoicePhase.success);
      expect(controller.state.transcript, 'bật đèn phòng khách');
      expect(controller.state.history, hasLength(1));
      await Future<void>.delayed(Duration.zero);
      expect(speaker.played, ['data:audio/mpeg;base64,AAAA']);

      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(controller.state.phase, VoicePhase.idle);
    },
  );

  test('không nghe thấy gì → báo lỗi, không gọi server', () async {
    final listening = controller.startListening();
    await Future<void>.delayed(Duration.zero);
    recorder.last!.completer.complete(
      const CaptureResult(reason: CaptureEndReason.noSpeech),
    );
    await listening;
    expect(api.audioCalls, isEmpty);
    expect(controller.state.phase, VoicePhase.error);
    expect(controller.state.result!.message, kVoiceNoSpeechMessage);
  });

  test('micro không trả âm thanh → hướng dẫn bật mic máy ảo', () async {
    final listening = controller.startListening();
    await Future<void>.delayed(Duration.zero);
    recorder.last!.completer.complete(
      const CaptureResult(reason: CaptureEndReason.noAudio),
    );
    await listening;
    expect(api.audioCalls, isEmpty);
    expect(controller.state.phase, VoicePhase.error);
    expect(controller.state.result!.message, kVoiceNoAudioMessage);
  });

  test('micro bị từ chối → thông báo cấp quyền', () async {
    recorder.deny = true;
    await controller.startListening();
    expect(controller.state.result!.message, kVoiceMicDeniedMessage);
  });

  test('lệnh mẫu: sửa transcript rồi gọi /process', () async {
    await controller.open(homeId: 'h1', userId: 'u1');
    await controller.sendCommand('tắc đèn phòng khách');
    expect(api.textCalls.single.text, 'tắt đèn phòng khách');
  });

  test('mất kết nối → Offline + phát MP3 dự phòng trong app', () async {
    api.error = const VoiceServiceException();
    await controller.sendCommand('bật đèn');
    expect(controller.state.serviceOnline, isFalse);
    expect(controller.state.result!.errorCode, 'CONNECTION_ERROR');
    await Future<void>.delayed(Duration.zero);
    expect(speaker.played, ['asset:audio/voice-offline.mp3']);
  });

  test('âm thanh server lỗi → chuyển sang MP3 dự phòng', () async {
    api.response = const VoiceCommandResponse(
      success: false,
      message: 'Đèn phòng khách đang ngoại tuyến',
      errorCode: 'DEVICE_OFFLINE',
      audioData: 'data:audio/mpeg;base64,BROKEN',
    );
    speaker.outcome = (s) =>
        s.startsWith('data:') ? SpeakOutcome.failed : SpeakOutcome.completed;
    await controller.sendCommand('bật đèn');
    await Future<void>.delayed(Duration.zero);
    expect(speaker.played, [
      'data:audio/mpeg;base64,BROKEN',
      'asset:audio/voice-device-offline.mp3',
    ]);
  });

  test('tắt giọng phản hồi thì không phát', () async {
    await controller.toggleTts();
    await controller.sendCommand('bật đèn');
    expect(speaker.played, isEmpty);
  });

  test('đóng sheet khi đang chờ → bỏ qua kết quả về muộn', () async {
    final pending = controller.sendCommand('bật đèn');
    controller.close();
    await pending;
    expect(controller.state.result, isNull);
    expect(controller.state.phase, VoicePhase.idle);
  });

  testWidgets('sheet chỉ có micro + lệnh mẫu, không có ô nhập chữ', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          voiceAssistantControllerProvider.overrideWith((ref) => controller),
        ],
        child: const MaterialApp(home: Scaffold(body: VoiceAssistantSheet())),
      ),
    );
    expect(find.text('Trợ lý giọng nói HESTA'), findsOneWidget);
    expect(find.text('Nhấn vào micro để nói'), findsOneWidget);
    expect(find.text('"Tắt tất cả đèn"'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.ensureVisible(find.text('"Tắt tất cả đèn"'));
    await tester.tap(find.text('"Tắt tất cả đèn"'));
    await tester.pumpAndSettle();
    expect(api.textCalls.single.text, 'Tắt tất cả đèn');
    expect(find.text('Thành công'), findsOneWidget);
    expect(find.text('Đã bật đèn phòng khách'), findsOneWidget);
  });
}
