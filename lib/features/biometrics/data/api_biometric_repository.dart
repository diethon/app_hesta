import 'package:dio/dio.dart';

import '../../../core/exceptions/app_exception.dart';
import '../../../core/network/error_mapper.dart';
import '../../../core/network/network_client.dart';
import '../domain/biometric_models.dart';
import '../domain/biometric_repository.dart';

class ApiBiometricRepository implements BiometricRepository {
  ApiBiometricRepository(this._client);

  final NetworkClient _client;

  /// Video khuôn mặt có thể vài MB: cho phép upload lâu hơn request thường.
  static const _uploadTimeout = Duration(minutes: 3);

  String _home(String homeId) => '/api/v1/homes/$homeId';

  @override
  Future<BiometricOverview> getOverview(String homeId) => _call(
    () => _client.get<dynamic>('${_home(homeId)}/biometrics'),
    (json) => BiometricOverview.fromJson(json as Map<String, dynamic>),
    'Không thể tải vân tay & khuôn mặt',
  );

  @override
  Future<Fingerprint> startFingerprintEnrollment({
    required String homeId,
    required String doorDeviceId,
    required String label,
    String? userId,
  }) => _call(
    () => _client.post<dynamic>(
      '${_home(homeId)}/fingerprints',
      data: {'doorDeviceId': doorDeviceId, 'label': label, 'userId': userId},
    ),
    _fingerprint,
    'Không thể bắt đầu đăng ký vân tay',
  );

  @override
  Future<Fingerprint> getFingerprint(String homeId, String fingerprintId) =>
      _call(
        () => _client.get<dynamic>(
          '${_home(homeId)}/fingerprints/$fingerprintId',
        ),
        _fingerprint,
        'Không thể tải tiến trình đăng ký',
      );

  @override
  Future<Fingerprint> cancelFingerprintEnrollment(
    String homeId,
    String fingerprintId,
  ) => _call(
    () => _client.post<dynamic>(
      '${_home(homeId)}/fingerprints/$fingerprintId/cancel',
    ),
    _fingerprint,
    'Không thể hủy đăng ký',
  );

  @override
  Future<Fingerprint> updateFingerprint({
    required String homeId,
    required String fingerprintId,
    required String label,
    String? userId,
  }) => _call(
    () => _client.put<dynamic>(
      '${_home(homeId)}/fingerprints/$fingerprintId',
      data: {'label': label, 'userId': userId},
    ),
    _fingerprint,
    'Không thể lưu vân tay',
  );

  @override
  Future<void> deleteFingerprint(String homeId, String fingerprintId) => _call(
    () => _client.dio.delete<dynamic>(
      '${_home(homeId)}/fingerprints/$fingerprintId',
    ),
    (_) {},
    'Không thể xóa vân tay',
  );

  @override
  Future<void> syncFingerprints(String homeId, String doorDeviceId) => _call(
    () => _client.post<dynamic>(
      '${_home(homeId)}/fingerprints/sync',
      data: {'doorDeviceId': doorDeviceId},
    ),
    (_) {},
    'Không thể đồng bộ vân tay với cửa',
  );

  @override
  Future<FaceProfile> createFaceProfile({
    required String homeId,
    required String displayName,
    required String videoPath,
    String? userId,
    String? doorDeviceId,
    bool unlockEnabled = true,
    void Function(double progress)? onUploadProgress,
  }) async {
    final form = FormData.fromMap({
      'displayName': displayName,
      'unlockEnabled': unlockEnabled.toString(),
      if (userId != null) 'userId': userId,
      if (doorDeviceId != null) 'doorDeviceId': doorDeviceId,
      'video': await _video(videoPath),
    });
    return _call(
      () => _client.dio.post<dynamic>(
        '${_home(homeId)}/face-profiles',
        data: form,
        options: Options(sendTimeout: _uploadTimeout),
        onSendProgress: _progress(onUploadProgress),
      ),
      _face,
      'Không thể tải video khuôn mặt',
    );
  }

  @override
  Future<FaceProfile> replaceFaceVideo({
    required String homeId,
    required String profileId,
    required String videoPath,
    void Function(double progress)? onUploadProgress,
  }) async {
    final form = FormData.fromMap({'video': await _video(videoPath)});
    return _call(
      () => _client.dio.put<dynamic>(
        '${_home(homeId)}/face-profiles/$profileId/sample',
        data: form,
        options: Options(sendTimeout: _uploadTimeout),
        onSendProgress: _progress(onUploadProgress),
      ),
      _face,
      'Không thể tải video khuôn mặt',
    );
  }

  @override
  Future<FaceProfile> updateFaceProfile({
    required String homeId,
    required String profileId,
    required String displayName,
    required bool unlockEnabled,
    String? userId,
    String? doorDeviceId,
  }) => _call(
    () => _client.put<dynamic>(
      '${_home(homeId)}/face-profiles/$profileId',
      data: {
        'displayName': displayName,
        'unlockEnabled': unlockEnabled,
        'userId': userId,
        'doorDeviceId': doorDeviceId,
      },
    ),
    _face,
    'Không thể lưu hồ sơ khuôn mặt',
  );

  @override
  Future<void> deleteFaceProfile(String homeId, String profileId) => _call(
    () => _client.dio.delete<dynamic>(
      '${_home(homeId)}/face-profiles/$profileId',
    ),
    (_) {},
    'Không thể xóa hồ sơ khuôn mặt',
  );

  @override
  Future<List<FaceProfile>> getFaceProfiles(String homeId) => _call(
    () => _client.get<dynamic>('${_home(homeId)}/face-profiles'),
    (json) => [
      for (final item in (json as List?) ?? const [])
        if (item is Map) FaceProfile.fromJson(Map<String, dynamic>.from(item)),
    ],
    'Không thể tải hồ sơ khuôn mặt',
  );

  @override
  Future<List<BiometricAccessLog>> getAccessLogs(
    String homeId, {
    int limit = 50,
  }) => _call(
    () => _client.get<dynamic>(
      '${_home(homeId)}/biometrics/access-logs',
      queryParameters: {'limit': limit},
    ),
    (json) => [
      for (final item in (json as List?) ?? const [])
        if (item is Map)
          BiometricAccessLog.fromJson(Map<String, dynamic>.from(item)),
    ],
    'Không thể tải lịch sử mở cửa',
  );

  // ------------------------------------------------------------------ helpers

  static Fingerprint _fingerprint(Object? json) =>
      Fingerprint.fromJson(Map<String, dynamic>.from(json! as Map));

  static FaceProfile _face(Object? json) =>
      FaceProfile.fromJson(Map<String, dynamic>.from(json! as Map));

  static Future<MultipartFile> _video(String path) {
    final name = path.split(RegExp(r'[\\/]')).last;
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : 'mp4';
    final subtype = ext == 'mov' ? 'quicktime' : ext;
    return MultipartFile.fromFile(
      path,
      filename: name.contains('.') ? name : '$name.mp4',
      contentType: DioMediaType('video', subtype),
    );
  }

  static ProgressCallback? _progress(void Function(double)? callback) =>
      callback == null
      ? null
      : (sent, total) {
          if (total > 0) callback(sent / total);
        };

  Future<T> _call<T>(
    Future<Response<dynamic>> Function() request,
    T Function(Object? result) parse,
    String failureMessage,
  ) async {
    try {
      final response = await request();
      final raw = response.data;
      final body =
          raw is Map && (raw.containsKey('result') || raw.containsKey('code'))
          ? raw['result']
          : raw;
      return parse(body);
    } on DioException catch (e) {
      throw mapDioException(e);
    } catch (e) {
      if (e is AppException) rethrow;
      throw NetworkException('$failureMessage: $e');
    }
  }
}
