import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../features/authentication/domain/auth_repository.dart';
import '../exceptions/app_exception.dart';
import '../storage/token_storage.dart';

/// Gắn Bearer token và tự làm mới phiên đăng nhập.
///
/// Access token của backend_hesta chỉ sống 1 giờ. Interceptor:
/// - làm mới TRƯỚC khi gửi nếu token sắp hết hạn (≤ 60 giây), để lệnh điều
///   khiển không bị từ chối giữa chừng;
/// - nếu vẫn nhận 401 thì làm mới rồi gửi lại request đúng một lần.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required TokenStore tokenStorage,
    required AuthRepository authRepository,
    this.onSessionExpired,
  }) : _tokenStorage = tokenStorage,
       _authRepository = authRepository;

  final TokenStore _tokenStorage;
  final AuthRepository _authRepository;

  /// Gọi khi refresh token bị từ chối (phiên thật sự hết hạn) để app đưa
  /// người dùng về màn đăng nhập thay vì treo với token đã bị xoá.
  final void Function()? onSessionExpired;

  /// Dùng chung cho MỌI interceptor (backend, camera AI, voice...): refresh
  /// token của backend chỉ dùng được 1 lần, nên hai lần làm mới song song từ
  /// hai client khác nhau sẽ khiến lần sau thất bại và xoá mất phiên.
  static Completer<void>? _refreshCompleter;

  static const _refreshMargin = Duration(seconds: 60);

  /// Access token hiện tại, làm mới trước nếu sắp hết hạn. Dùng cho kết nối
  /// không đi qua Dio (VD luồng MJPEG camera AI qua `HttpClient`).
  Future<String?> validAccessToken() async {
    var accessToken = await _tokenStorage.readAccessToken();
    if (accessToken != null &&
        accessToken.isNotEmpty &&
        _expiresSoon(accessToken)) {
      try {
        await _refreshTokenOnce();
        accessToken = await _tokenStorage.readAccessToken();
      } catch (_) {
        // Không làm mới được: cứ gửi, server trả 401 thì bên gọi xử lý.
      }
    }
    return accessToken;
  }

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final accessToken = _isAuthEndpoint(options)
        ? await _tokenStorage.readAccessToken()
        : await validAccessToken();
    if (accessToken != null && accessToken.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $accessToken';
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final statusCode = err.response?.statusCode;
    final alreadyRetried = err.requestOptions.extra['tokenRetried'] == true;
    if (statusCode != 401 ||
        alreadyRetried ||
        _isAuthEndpoint(err.requestOptions)) {
      handler.next(err);
      return;
    }

    // Mỗi nhánh gọi handler đúng MỘT lần, và gọi ngoài try để lỗi phát sinh
    // phía sau handler không bị bắt lại rồi gọi handler lần nữa.
    try {
      await _refreshTokenOnce();
    } on UnauthorizedException {
      await _tokenStorage.clear();
      onSessionExpired?.call();
      handler.next(err);
      return;
    } catch (_) {
      // Lỗi mạng / server khi làm mới: giữ phiên, trả lỗi gốc.
      handler.next(err);
      return;
    }

    final Response<dynamic> response;
    try {
      final request = err.requestOptions..extra['tokenRetried'] = true;
      final dio = Dio(BaseOptions(baseUrl: request.baseUrl));
      final accessToken = await _tokenStorage.readAccessToken();
      request.headers['Authorization'] = 'Bearer $accessToken';
      response = await dio.fetch<dynamic>(request);
    } on DioException catch (retryError) {
      handler.next(retryError);
      return;
    } catch (_) {
      handler.next(err);
      return;
    }
    handler.resolve(response);
  }

  bool _isAuthEndpoint(RequestOptions options) =>
      options.path.contains('/api/v1/auth/');

  /// Đọc `exp` trong payload JWT (không cần xác thực chữ ký ở client).
  static bool _expiresSoon(String jwt) {
    try {
      final parts = jwt.split('.');
      if (parts.length != 3) return false;
      final payload =
          jsonDecode(
                utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
              )
              as Map<String, dynamic>;
      final exp = payload['exp'];
      if (exp is! num) return false;
      final expiry = DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000);
      return DateTime.now().add(_refreshMargin).isAfter(expiry);
    } catch (_) {
      return false;
    }
  }

  Future<void> _refreshTokenOnce() async {
    final existing = _refreshCompleter;
    if (existing != null) {
      return existing.future;
    }

    final completer = Completer<void>();
    // Không có request nào khác chờ refresh thì lỗi của completer
    // không được ai lắng nghe → tránh unhandled async error.
    completer.future.ignore();
    _refreshCompleter = completer;
    try {
      await _authRepository.refreshToken();
      completer.complete();
    } catch (error, stackTrace) {
      completer.completeError(error, stackTrace);
      rethrow;
    } finally {
      _refreshCompleter = null;
    }
  }
}
