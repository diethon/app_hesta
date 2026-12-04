import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/error_mapper.dart';
import '../../../core/network/network_client.dart';
import '../../authentication/presentation/auth_controller.dart';
import '../../home/data/home_providers.dart';
import '../domain/member_models.dart';

final memberRepositoryProvider = Provider<MemberRepository>(
  (ref) => MemberRepository(ref.watch(cloudApiClientProvider)),
);

final homeMembersProvider = FutureProvider.autoDispose<List<HomeMember>>((
  ref,
) async {
  final homeId = ref.watch(currentHomeIdProvider);
  if (homeId == null) return const [];
  final members = await ref.watch(memberRepositoryProvider).list(homeId);
  // Chủ nhà lên đầu, sau đó theo ngày tham gia (giống web).
  members.sort((a, b) {
    if (a.isOwner != b.isOwner) return a.isOwner ? -1 : 1;
    final ja = a.joinedAt ?? DateTime(2000);
    final jb = b.joinedAt ?? DateTime(2000);
    return ja.compareTo(jb);
  });
  return members;
});

/// Vai trò của người đang đăng nhập trong nhà hiện tại.
final myHomeRoleProvider = Provider.autoDispose<MemberRole?>((ref) {
  final userId = ref.watch(authControllerProvider).session?.userId;
  final members = ref.watch(homeMembersProvider).valueOrNull;
  if (members != null && userId != null) {
    for (final m in members) {
      if (m.id == userId) return m.role;
    }
  }
  final homes = ref.watch(myHomesProvider).valueOrNull;
  if (homes != null && homes.isNotEmpty && homes.first.role != null) {
    return MemberRole.parse(homes.first.role);
  }
  return null;
});

final memberAccessProvider = FutureProvider.autoDispose
    .family<MemberAccessDetail, String>((ref, userId) {
      final homeId = ref.watch(currentHomeIdProvider);
      if (homeId == null) throw StateError('Chưa có nhà nào được chọn.');
      return ref.watch(memberRepositoryProvider).access(homeId, userId);
    });

class MemberRepository {
  MemberRepository(this._client);

  final NetworkClient _client;

  String _home(String homeId) => '/api/v1/homes/$homeId';

  Future<List<HomeMember>> list(String homeId) => _guard(() async {
    final response = await _client.get<dynamic>('${_home(homeId)}/members');
    final result = _result(response.data);
    if (result is! List) return <HomeMember>[];
    return [
      for (final m in result)
        if (m is Map) HomeMember.fromJson(Map<String, dynamic>.from(m)),
    ];
  });

  Future<void> updateRole(String homeId, String memberId, MemberRole role) =>
      _guard(
        () => _client.dio.put<dynamic>(
          '${_home(homeId)}/members/$memberId/role',
          queryParameters: {'role': role.api},
        ),
      );

  Future<void> remove(String homeId, String memberId) => _guard(
    () => _client.dio.delete<dynamic>('${_home(homeId)}/members/$memberId'),
  );

  Future<MemberAccessDetail> access(String homeId, String userId) =>
      _guard(() async {
        final response = await _client.get<dynamic>(
          '${_home(homeId)}/members/$userId/access',
        );
        return MemberAccessDetail.fromJson(
          Map<String, dynamic>.from(_result(response.data) as Map),
        );
      });

  Future<MemberAccessDetail> updateAccess(
    String homeId,
    String userId,
    MemberAccessUpdate update,
  ) => _guard(() async {
    final response = await _client.put<dynamic>(
      '${_home(homeId)}/members/$userId/access',
      data: update.toJson(),
    );
    return MemberAccessDetail.fromJson(
      Map<String, dynamic>.from(_result(response.data) as Map),
    );
  });

  /// Tạo lời mời (mã + liên kết). Có email thì backend gửi thư mời luôn.
  Future<HomeInvitation> invite(String homeId, {String? email}) =>
      _guard(() async {
        final response = await _client.dio.post<dynamic>(
          '${_home(homeId)}/invitations',
          queryParameters: {
            if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
          },
        );
        return HomeInvitation.fromJson(
          Map<String, dynamic>.from(_result(response.data) as Map),
        );
      });

  /// Tham gia nhà bằng mã mời hoặc token.
  Future<void> join(String codeOrToken) => _guard(
    () => _client.dio.post<dynamic>(
      '/api/v1/homes/join',
      queryParameters: {'codeOrToken': codeOrToken.trim()},
    ),
  );

  static Object? _result(Object? body) =>
      body is Map ? (body['result'] ?? body['data']) : body;

  static Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (error) {
      throw mapDioException(error);
    }
  }
}
