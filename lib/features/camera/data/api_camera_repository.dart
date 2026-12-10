import 'package:dio/dio.dart';
import '../../../core/exceptions/app_exception.dart';
import '../../../core/network/error_mapper.dart';
import '../../../core/network/network_client.dart';
import '../domain/camera_repository.dart';
import '../domain/fall_incident.dart';
import 'mock_camera_repository.dart';

class ApiCameraRepository implements CameraRepository {
  ApiCameraRepository(
    this._client, {
    required String cloudBaseUrl,
    String? localEdgeBaseUrl,
  }) : _cloudBaseUrl = cloudBaseUrl.replaceFirst(RegExp(r'/+$'), ''),
       _localEdgeUrl = localEdgeBaseUrl?.replaceFirst(RegExp(r'/+$'), '');

  final NetworkClient _client;
  final String _cloudBaseUrl;
  final String? _localEdgeUrl;

  String? _cameraPath(String? homeId) => homeId == null || homeId.isEmpty
      ? null
      : '/api/v1/homes/${Uri.encodeComponent(homeId)}/fall-camera';

  final Dio _edgeDio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 2),
      receiveTimeout: const Duration(seconds: 2),
    ),
  );

  @override
  String videoFeedUrl(String? homeId) {
    if (_localEdgeUrl != null) return '$_localEdgeUrl/video_feed';
    final path = _cameraPath(homeId);
    return path == null ? '' : '$_cloudBaseUrl$path/video_feed';
  }

  @override
  Future<List<FallIncident>> getActiveIncidents(String? homeId) async {
    try {
      final path = homeId != null && homeId.isNotEmpty
          ? '/api/v1/emergency/fall/active?homeId=$homeId'
          : '/api/v1/emergency/fall/active';

      final response = await _client.get<dynamic>(path);
      final rawData = response.data;
      final body = rawData is Map
          ? (rawData['result'] ?? rawData['data'] ?? rawData)
          : rawData;

      if (body is List) {
        return body
            .whereType<Map>()
            .map(
              (json) => FallIncident.fromJson(Map<String, dynamic>.from(json)),
            )
            .toList();
      }
      return const <FallIncident>[];
    } on DioException catch (e) {
      throw mapDioException(e);
    } catch (e) {
      if (e is AppException) {
        rethrow;
      }
      return const <FallIncident>[];
    }
  }

  @override
  Future<void> dismissIncident(
    String id, {
    String note = 'Người dùng bấm xác nhận an toàn (Tôi ổn)',
    String? homeId,
  }) async {
    try {
      await _client.post<dynamic>(
        '/api/v1/emergency/fall/$id/dismiss',
        data: {'note': note},
      );
    } catch (_) {
      if (_localEdgeUrl == null) return;
    }
    // Also notify local AI engine
    await dismissAiLocal(homeId: homeId);
  }

  @override
  Future<void> acknowledgeIncident(String id) async {
    try {
      await _client.post<dynamic>('/api/v1/emergency/fall/$id/acknowledge');
    } catch (_) {
      // Ignored
    }
  }

  @override
  Future<void> resolveIncident(
    String id, {
    String note = 'Đã cấp cứu an toàn',
    String? homeId,
  }) async {
    try {
      await _client.dio.post<dynamic>(
        '/api/v1/emergency/fall/$id/resolve',
        queryParameters: {'note': note},
      );
    } catch (_) {
      if (_localEdgeUrl == null) return;
    }
    await dismissAiLocal(homeId: homeId);
  }

  @override
  Future<AiStatus?> checkAiStatus({String? homeId}) async {
    final path = _cameraPath(homeId);
    final local = _localEdgeUrl;
    if (local == null && path == null) return null;
    try {
      final res = local != null
          ? await _edgeDio.get<dynamic>('$local/api/status')
          : await _client.dio.get<dynamic>(
              '$path/api/status',
              options: Options(followRedirects: false),
            );
      if (res.data is Map<String, dynamic>) {
        return AiStatus.fromJson(res.data as Map<String, dynamic>);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> triggerDemoFall({String? homeId}) =>
      _postCameraAction(homeId, 'trigger_demo_fall');

  @override
  Future<bool> dismissAiLocal({String? homeId}) =>
      _postCameraAction(homeId, 'dismiss');

  Future<bool> _postCameraAction(String? homeId, String action) async {
    final path = _cameraPath(homeId);
    final local = _localEdgeUrl;
    if (local == null && path == null) return false;
    try {
      final res = local != null
          ? await _edgeDio.post<dynamic>('$local/api/$action')
          : await _client.dio.post<dynamic>(
              '$path/api/$action',
              options: Options(followRedirects: false),
            );
      if (res.data is Map) {
        return res.data['success'] == true || res.data['status'] == 'ok';
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<DemoVideoItem>> getDemoVideos() async {
    final local = _localEdgeUrl;
    if (local == null) return const [];
    try {
      final res = await _edgeDio.get<dynamic>('$local/api/video/list');
      final data = res.data;
      if (data is Map && data['videos'] is List) {
        return (data['videos'] as List)
            .whereType<Map>()
            .map((m) => DemoVideoItem.fromJson(Map<String, dynamic>.from(m)))
            .toList();
      }
    } catch (_) {
      // Fallback below when local AI edge server is unreachable
    }
    return MockCameraRepository().getDemoVideos();
  }

  @override
  Future<bool> selectDemoVideo(String videoId) async {
    final local = _localEdgeUrl;
    if (local == null) return false;
    try {
      final res = await _edgeDio.post<dynamic>(
        '$local/api/video/select',
        data: {'video_id': videoId},
      );
      if (res.data is Map) {
        return res.data['success'] == true;
      }
      return true;
    } catch (_) {
      return false;
    }
  }
}
