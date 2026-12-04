import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/providers.dart';
import '../../../core/network/auth_interceptor.dart';
import '../../../core/network/network_client.dart';
import '../../../core/storage/token_storage.dart';
import '../../authentication/data/auth_providers.dart';
import '../domain/perception_models.dart';

/// Địa chỉ mặc định của perception service (FastAPI `uvicorn app.api:app --port 8000` trên máy có camera).
/// - Dev (tablet cắm USB): `adb reverse tcp:8000 tcp:8000` rồi dùng 127.0.0.1.
/// - Production: `https://api.hesta.homes/perception` (nginx trên VPS -> tunnel -> Orange Pi), cần JWT.
const kDefaultPerceptionUrl = String.fromEnvironment(
  'PERCEPTION_API_BASE_URL',
  defaultValue: 'http://127.0.0.1:8000',
);
const _prefsKey = 'perception_api_base_url';

class PerceptionException implements Exception {
  const PerceptionException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  bool get pinRejected => statusCode == 403;

  @override
  String toString() => message;
}

class PerceptionClient {
  PerceptionClient(String baseUrl, {AuthInterceptor? auth})
    : _auth = auth,
      _dio = Dio(
        BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 15),
          sendTimeout: const Duration(seconds: 10),
          headers: {'Accept': 'application/json'},
        ),
      ) {
    // Qua VPS, nginx chỉ cho qua request có JWT hợp lệ. Gọi thẳng perception service (dev) thì header thừa
    // nhưng vô hại.
    if (auth != null) _dio.interceptors.add(auth);
  }

  final Dio _dio;
  final AuthInterceptor? _auth;

  /// Header cho kết nối không đi qua Dio (luồng MJPEG).
  Future<Map<String, String>> streamHeaders() async {
    final token = await _auth?.validAccessToken();
    return {
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  String get baseUrl => _dio.options.baseUrl;

  Future<Map<String, dynamic>> _call(
    String method,
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    String? pin,
  }) async {
    try {
      final res = await _dio.request<dynamic>(
        path,
        data: body,
        queryParameters: query,
        options: Options(
          method: method,
          headers: {if (pin != null && pin.isNotEmpty) 'X-Parent-Pin': pin},
        ),
      );
      final data = res.data;
      return data is Map ? Map<String, dynamic>.from(data) : const {};
    } on DioException catch (e) {
      throw PerceptionException(
        _message(e),
        statusCode: e.response?.statusCode,
      );
    }
  }

  static String _message(DioException e) {
    final data = e.response?.data;
    if (data is Map) {
      final detail = data['detail'];
      if (detail is String) return detail;
      if (detail is Map && detail['message'] is String) {
        return detail['message'] as String;
      }
      if (detail is Map && detail['errors'] is List) {
        return (detail['errors'] as List).join(', ');
      }
    }
    return switch (e.type) {
      DioExceptionType.connectionTimeout || DioExceptionType.connectionError =>
        'Không kết nối được máy chủ camera AI',
      DioExceptionType.receiveTimeout => 'Máy chủ camera AI phản hồi quá lâu',
      _ =>
        e.response?.statusCode != null
            ? 'Lỗi máy chủ camera AI (${e.response!.statusCode})'
            : 'Không kết nối được máy chủ camera AI',
    };
  }

  // ─────────────────────────────────────────── camera
  Future<AiCameraList> cameras() async =>
      AiCameraList.fromJson(await _call('GET', '/cameras'));

  Future<AiCamera> camera(String key, {int log = 80}) async =>
      AiCamera.fromJson(
        await _call('GET', '/cameras/$key', query: {'log': log}),
      );

  Future<AiCamera> startCamera(
    String key, {
    String? child,
    bool dryRun = false,
  }) async => AiCamera.fromJson(
    await _call(
      'POST',
      '/cameras/$key/start',
      body: {'child': ?child, 'dryRun': dryRun},
    ),
  );

  Future<AiCamera> stopCamera(String key) async =>
      AiCamera.fromJson(await _call('POST', '/cameras/$key/stop'));

  Future<void> stopAll() => _call('POST', '/cameras/stop-all');

  /// Nút trong app = phím trên cửa sổ camera của chế độ AI đang chạy.
  Future<void> sendKey(String camera, String key) =>
      _call('POST', '/cameras/$camera/key', body: {'key': key});

  /// Luồng MJPEG: hình AI (đã vẽ nhận diện) khi camera đang chạy AI, hình trực tiếp khi chưa.
  String streamUrl(String key) => '$baseUrl/cameras/$key/stream';

  Future<Uint8List> snapshot(String key) async {
    try {
      final res = await _dio.get<List<int>>(
        '/cameras/$key/snapshot',
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 12),
        ),
      );
      return Uint8List.fromList(res.data ?? const []);
    } on DioException catch (e) {
      throw PerceptionException(
        _message(e),
        statusCode: e.response?.statusCode,
      );
    }
  }

  // ─────────────────────────────────────────── khuôn mặt
  Future<FaceOverview> faces() async =>
      FaceOverview.fromJson(await _call('GET', '/faces'));

  Future<void> enrollFace(
    String name, {
    required String camera,
    bool overwrite = false,
  }) => _call(
    'POST',
    '/faces/enroll',
    body: {'name': name, 'camera': camera, 'overwrite': overwrite},
  );

  Future<void> deleteFace(String id) => _call('DELETE', '/faces/$id');

  // ─────────────────────────────────────────── phòng con
  Future<StudyOverview> study() async =>
      StudyOverview.fromJson(await _call('GET', '/study'));

  Future<double> convert(
    String childId, {
    required double studyMinutes,
    required double playMinutes,
    double? minutes,
    String? pin,
  }) async {
    final res = await _call(
      'POST',
      '/study/children/$childId/convert',
      body: {
        'studyMinutes': studyMinutes,
        'playMinutes': playMinutes,
        'minutes': ?minutes,
      },
      pin: pin,
    );
    return (res['gainedSeconds'] as num?)?.toDouble() ?? 0;
  }

  Future<String?> startPlay(
    String childId, {
    required String device,
    double? minutes,
    bool powerOn = true,
    String? pin,
  }) async {
    final res = await _call(
      'POST',
      '/study/children/$childId/play',
      body: {'device': device, 'minutes': ?minutes, 'powerOn': powerOn},
      pin: pin,
    );
    return (res['power'] as Map?)?['message'] as String?;
  }

  Future<String?> stopPlay(String sessionId, {String? pin}) async {
    final res = await _call(
      'POST',
      '/study/sessions/$sessionId/stop',
      body: {'powerOff': true},
      pin: pin,
    );
    return (res['power'] as Map?)?['message'] as String?;
  }

  // ─────────────────────────────────────────── garage
  Future<GarageOverview> garage() async =>
      GarageOverview.fromJson(await _call('GET', '/garage'));

  /// Lịch sử xe ra vào garage, mới nhất trước (nhẹ hơn [garage]).
  Future<List<PlateEvent>> garageEvents({int limit = 10}) async {
    final res = await _call('GET', '/garage/events', query: {'limit': limit});
    final list = res['events'];
    return list is List
        ? [
            for (final e in list)
              if (e is Map<String, dynamic>) PlateEvent.fromJson(e),
          ]
        : const [];
  }

  Future<AllowedPlate> addPlate(String plate, String owner) async =>
      AllowedPlate.fromJson(
        (await _call(
              'POST',
              '/garage/plates',
              body: {'plate': plate, 'owner': owner},
            ))['plate']
            as Map<String, dynamic>,
      );

  Future<void> removePlate(String plate) =>
      _call('DELETE', '/garage/plates/${Uri.encodeComponent(plate)}');

  Future<void> setAntiSpoof(bool enabled) =>
      _call('PUT', '/garage/settings', body: {'antiSpoof': enabled});

  // ─────────────────────────────────────────── giám sát con
  Future<MonitorStatus> monitorStatus() async =>
      MonitorStatus.fromJson(await _call('GET', '/monitor/status'));

  Future<void> updateMonitor({
    bool? active,
    double? tvMinutes,
    double? computerMinutes,
    double? repeatMinutes,
  }) => _call(
    'PUT',
    '/monitor/settings',
    body: {
      'active': ?active,
      'alert_minutes': ?tvMinutes,
      'computer_alert_minutes': ?computerMinutes,
      'repeat_minutes': ?repeatMinutes,
    },
  );

  Future<List<MonitorAlert>> monitorAlerts({int limit = 50}) async {
    final res = await _call('GET', '/monitor/alerts', query: {'limit': limit});
    return [
      for (final a in (res['alerts'] as List? ?? const []))
        if (a is Map) MonitorAlert.fromJson(Map<String, dynamic>.from(a)),
    ];
  }

  /// Thông báo mới (quá giờ TV / máy tính, người lạ trước cửa) sau mốc [since]
  /// (giây epoch của máy chạy perception service). Không có [since] -> chỉ lấy mốc.
  Future<PerceptionNotifications> notifications({double? since}) async =>
      PerceptionNotifications.fromJson(
        await _call(
          'GET',
          '/notifications',
          query: {if (since != null) 'since': since},
        ),
      );

  Future<String> powerOff(String device) async {
    final res = await _call('POST', '/monitor/devices/$device/power-off');
    return (res['message'] as String?) ?? 'Đã gửi lệnh tắt';
  }
}

// ─────────────────────────────────────────────────────────── providers

final perceptionBaseUrlProvider = StateProvider<String>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final saved = prefs.getString(_prefsKey);
  return (saved == null || saved.isEmpty) ? kDefaultPerceptionUrl : saved;
});

Future<void> savePerceptionBaseUrl(WidgetRef ref, String url) async {
  var value = url.trim();
  if (value.isNotEmpty && !value.startsWith('http')) value = 'http://$value';
  if (value.endsWith('/')) value = value.substring(0, value.length - 1);
  final prefs = ref.read(sharedPreferencesProvider);
  if (value.isEmpty || value == kDefaultPerceptionUrl) {
    await prefs.remove(_prefsKey);
    value = kDefaultPerceptionUrl;
  } else {
    await prefs.setString(_prefsKey, value);
  }
  ref.read(perceptionBaseUrlProvider.notifier).state = value;
}

final perceptionClientProvider = Provider<PerceptionClient>(
  (ref) => PerceptionClient(
    ref.watch(perceptionBaseUrlProvider),
    auth: AuthInterceptor(
      tokenStorage: ref.watch(tokenStorageProvider),
      authRepository: ref.watch(authRepositoryProvider),
      onSessionExpired: sessionExpiredHandler(ref),
    ),
  ),
);

/// Mã PIN phụ huynh đã nhập đúng trong phiên này (chỉ giữ trong bộ nhớ).
final parentPinProvider = StateProvider<String?>((ref) => null);

final aiCamerasProvider = FutureProvider.autoDispose<AiCameraList>(
  (ref) => ref.watch(perceptionClientProvider).cameras(),
);

final aiCameraDetailProvider = FutureProvider.autoDispose
    .family<AiCamera, String>(
      (ref, key) => ref.watch(perceptionClientProvider).camera(key),
    );

final facesProvider = FutureProvider.autoDispose<FaceOverview>(
  (ref) => ref.watch(perceptionClientProvider).faces(),
);

final studyProvider = FutureProvider.autoDispose<StudyOverview>(
  (ref) => ref.watch(perceptionClientProvider).study(),
);

final garageProvider = FutureProvider.autoDispose<GarageOverview>(
  (ref) => ref.watch(perceptionClientProvider).garage(),
);

final monitorStatusProvider = FutureProvider.autoDispose<MonitorStatus>(
  (ref) => ref.watch(perceptionClientProvider).monitorStatus(),
);

final monitorAlertsProvider = FutureProvider.autoDispose<List<MonitorAlert>>(
  (ref) => ref.watch(perceptionClientProvider).monitorAlerts(),
);
