import 'package:dio/dio.dart';

import '../../../core/exceptions/app_exception.dart';
import '../../../core/network/error_mapper.dart';
import '../../../core/network/network_client.dart';
import '../domain/gesture_models.dart';
import '../domain/gesture_repository.dart';
import 'models/gesture_dto.dart';

class ApiGestureRepository implements GestureRepository {
  ApiGestureRepository(this._client);

  final NetworkClient _client;

  @override
  Future<GestureCatalog> getCatalog() => _call(
    () => _client.get<dynamic>('/api/v1/gestures/catalog'),
    GestureDto.catalogFromJson,
    'Không thể tải danh mục cử chỉ',
  );

  @override
  Future<HomeGestureShortcuts> getShortcuts(String homeId) => _call(
    () => _client.get<dynamic>('/api/v1/homes/$homeId/gesture-shortcuts'),
    GestureDto.shortcutsFromJson,
    'Không thể tải cử chỉ đã gán',
  );

  @override
  Future<GestureTargets> getTargets(String homeId) => _call(
    () => _client.get<dynamic>('/api/v1/homes/$homeId/gesture-targets'),
    GestureDto.targetsFromJson,
    'Không thể tải danh sách thiết bị / kịch bản',
  );

  @override
  Future<HomeGestureShortcuts> saveShortcuts({
    required String homeId,
    required List<GestureShortcut> shortcuts,
  }) => _call(
    () => _client.put<dynamic>(
      '/api/v1/homes/$homeId/gesture-shortcuts',
      data: GestureDto.saveRequest(shortcuts),
    ),
    GestureDto.shortcutsFromJson,
    'Không thể lưu cử chỉ',
  );

  @override
  Future<HomeGestureShortcuts> resetShortcuts(String homeId) => _call(
    () =>
        _client.dio.delete<dynamic>('/api/v1/homes/$homeId/gesture-shortcuts'),
    GestureDto.shortcutsFromJson,
    'Không thể xóa cử chỉ đã gán',
  );

  @override
  Future<GestureSettings> getSettings(String homeId) => _call(
    () => _client.get<dynamic>('/api/v1/homes/$homeId/gesture-settings'),
    GestureDto.settingsFromJson,
    'Không thể tải cài đặt cử chỉ',
  );

  @override
  Future<GestureSettings> saveSettings({
    required String homeId,
    int? idleTimeoutSeconds,
    Set<String>? disabledDeviceIds,
    bool? speakerAnnouncements,
    bool? requireActivation,
  }) => _call(
    () => _client.put<dynamic>(
      '/api/v1/homes/$homeId/gesture-settings',
      data: GestureDto.settingsRequest(
        idleTimeoutSeconds: idleTimeoutSeconds,
        disabledDeviceIds: disabledDeviceIds,
        speakerAnnouncements: speakerAnnouncements,
        requireActivation: requireActivation,
      ),
    ),
    GestureDto.settingsFromJson,
    'Không thể lưu cài đặt cử chỉ',
  );

  Future<T> _call<T>(
    Future<Response<dynamic>> Function() request,
    T Function(Map<String, dynamic>) parse,
    String failureMessage,
  ) async {
    try {
      final response = await request();
      final raw = response.data;
      final body = raw is Map ? (raw['result'] ?? raw['data'] ?? raw) : raw;
      if (body is Map) {
        return parse(Map<String, dynamic>.from(body));
      }
      throw NetworkException('$failureMessage: phản hồi không hợp lệ');
    } on DioException catch (e) {
      throw mapDioException(e);
    } catch (e) {
      if (e is AppException) rethrow;
      throw NetworkException('$failureMessage: $e');
    }
  }
}
