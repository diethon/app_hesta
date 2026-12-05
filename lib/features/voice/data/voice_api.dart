import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/auth_interceptor.dart';
import '../../../core/storage/token_storage.dart';
import '../../authentication/data/auth_providers.dart';
import '../domain/voice_models.dart';

/// Địa chỉ voice-service (FastAPI :8001 trên Orange Pi).
/// - Dev (máy thật cắm USB): `adb reverse tcp:8001 tcp:8001` rồi dùng 127.0.0.1.
/// - Production: `https://voice.hesta.homes` (nginx trên VPS -> tunnel -> Pi),
///   `/api/voice/*` cần JWT hợp lệ, `/api/voice/tts` và `/health` thì không.
const kDefaultVoiceServiceUrl = String.fromEnvironment(
  'VOICE_SERVICE_URL',
  defaultValue: 'http://127.0.0.1:8001',
);

/// Các endpoint giống hệt web (`frontend_hesta/src/services/voiceApi.ts`).
abstract interface class VoiceApi {
  String get baseUrl;

  /// `POST /api/voice/process` — lệnh dạng text (lệnh mẫu, lịch sử).
  Future<VoiceCommandResponse> processText({
    required String text,
    required String homeId,
    String? userId,
  });

  /// `POST /api/voice/process-audio` — WAV 16kHz mono PCM16, STT chạy trên
  /// voice-service (Sherpa-ONNX), không dùng dịch vụ STT đám mây.
  Future<VoiceCommandResponse> processAudio({
    required Uint8List wavBytes,
    required String homeId,
    String? userId,
  });

  /// `GET /health` — `true` khi `pipelineReady`.
  Future<bool> checkHealth();

  /// `GET /api/voice/suggestions` — lệnh mẫu theo phòng/thiết bị/kịch bản.
  Future<List<String>> suggestions(String homeId, {int limit = 6});

  /// Ghép đường dẫn tương đối của server (VD `audioUrl`) thành URL đầy đủ.
  String resolve(String path);
}

class HttpVoiceApi implements VoiceApi {
  HttpVoiceApi(String baseUrl, {Interceptor? auth, Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: _trimSlash(baseUrl),
              connectTimeout: const Duration(seconds: 5),
              headers: {'Accept': 'application/json'},
            ),
          ) {
    // voice.hesta.homes là public: nginx chỉ chuyển tiếp request có JWT người
    // dùng hợp lệ. Interceptor gắn Bearer token và tự làm mới khi sắp hết hạn.
    if (auth != null) _dio.interceptors.add(auth);
  }

  final Dio _dio;

  static const _commandTimeout = Duration(seconds: 15);
  static const _quickTimeout = Duration(seconds: 3);

  @override
  String get baseUrl => _dio.options.baseUrl;

  @override
  Future<VoiceCommandResponse> processText({
    required String text,
    required String homeId,
    String? userId,
  }) async {
    final data = await _send(
      () => _dio.post<dynamic>(
        '/api/voice/process',
        data: {
          'text': text,
          'homeId': homeId,
          if (userId != null && userId.isNotEmpty) 'userId': userId,
        },
        options: Options(
          contentType: Headers.jsonContentType,
          sendTimeout: _commandTimeout,
          receiveTimeout: _commandTimeout,
        ),
      ),
    );
    return VoiceCommandResponse.fromJson(data);
  }

  @override
  Future<VoiceCommandResponse> processAudio({
    required Uint8List wavBytes,
    required String homeId,
    String? userId,
  }) async {
    final data = await _send(
      () => _dio.post<dynamic>(
        '/api/voice/process-audio',
        queryParameters: {
          if (homeId.isNotEmpty) 'homeId': homeId,
          if (userId != null && userId.isNotEmpty) 'userId': userId,
        },
        // Gửi thẳng bytes WAV (không multipart) giống web `fetch(body: blob)`.
        data: wavBytes,
        options: Options(
          contentType: 'audio/wav',
          sendTimeout: _commandTimeout,
          receiveTimeout: _commandTimeout,
        ),
      ),
    );
    return VoiceCommandResponse.fromJson(data);
  }

  @override
  Future<bool> checkHealth() async {
    try {
      final res = await _dio.get<dynamic>(
        '/health',
        options: Options(receiveTimeout: _quickTimeout),
      );
      final body = res.data;
      return body is Map && body['pipelineReady'] == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<String>> suggestions(String homeId, {int limit = 6}) async {
    try {
      final res = await _dio.get<dynamic>(
        '/api/voice/suggestions',
        queryParameters: {
          if (homeId.isNotEmpty) 'homeId': homeId,
          'limit': limit,
        },
        options: Options(receiveTimeout: _quickTimeout),
      );
      final list = res.data is Map ? res.data['suggestions'] : null;
      if (list is! List) return const [];
      return [
        for (final s in list)
          if (s is String && s.trim().isNotEmpty) s,
      ];
    } catch (_) {
      return const [];
    }
  }

  @override
  String resolve(String path) =>
      path.startsWith('http') ? path : '$baseUrl$path';

  Future<Map<String, dynamic>> _send(
    Future<Response<dynamic>> Function() request,
  ) async {
    try {
      final res = await request();
      final body = res.data;
      if (body is Map) return Map<String, dynamic>.from(body);
      throw VoiceServiceException(
        statusCode: res.statusCode ?? 500,
        body: 'Phản hồi không hợp lệ',
      );
    } on DioException catch (e) {
      final response = e.response;
      if (response == null) throw VoiceServiceException(cause: e.type.name);
      throw VoiceServiceException(
        statusCode: response.statusCode,
        body: response.data?.toString() ?? '',
      );
    }
  }

  static String _trimSlash(String url) {
    var value = url.trim();
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }
}

final voiceApiProvider = Provider<VoiceApi>(
  (ref) => HttpVoiceApi(
    kDefaultVoiceServiceUrl,
    auth: AuthInterceptor(
      tokenStorage: ref.watch(tokenStorageProvider),
      authRepository: ref.watch(authRepositoryProvider),
    ),
  ),
);
