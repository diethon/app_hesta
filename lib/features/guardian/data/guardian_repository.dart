import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/error_mapper.dart';
import '../../../core/network/network_client.dart';
import '../domain/guardian_rule.dart';

final guardianRepositoryProvider = Provider<GuardianRepository>(
  (ref) => GuardianRepository(ref.watch(cloudApiClientProvider)),
);

/// Same endpoints as the web guardianApi.ts.
class GuardianRepository {
  GuardianRepository(this._client);

  final NetworkClient _client;

  String _base(String homeId) => '/api/v1/homes/$homeId/guardian-rules';

  Future<List<GuardianRule>> list(String homeId) async {
    try {
      final response = await _client.get<Map<String, dynamic>>(_base(homeId));
      final result = response.data?['result'];
      if (result is! List) return const [];
      return [
        for (final json in result.whereType<Map>())
          GuardianRule.fromJson(Map<String, dynamic>.from(json)),
      ];
    } on DioException catch (error) {
      throw mapDioException(error);
    }
  }

  Future<GuardianRule> create(String homeId, GuardianRuleInput input) =>
      _rule(() => _client.post(_base(homeId), data: input.toJson()));

  Future<GuardianRule> update(
    String homeId,
    String ruleId,
    GuardianRuleInput input, {
    required bool enabled,
  }) => _rule(
    () => _client.put(
      '${_base(homeId)}/$ruleId',
      data: {...input.toJson(), 'enabled': enabled},
    ),
  );

  Future<GuardianRule> setEnabled(String homeId, String ruleId, bool enabled) =>
      _rule(
        () => _client.dio.patch<dynamic>(
          '${_base(homeId)}/$ruleId/enabled',
          queryParameters: {'enabled': enabled},
        ),
      );

  Future<GuardianRule> setParentAway(String homeId, String ruleId, bool away) =>
      _rule(
        () => _client.dio.patch<dynamic>(
          '${_base(homeId)}/$ruleId/parent-away',
          queryParameters: {'away': away},
        ),
      );

  Future<GuardianRule> extend(String homeId, String ruleId, int extraMinutes) =>
      _rule(
        () => _client.dio.post<dynamic>(
          '${_base(homeId)}/$ruleId/extend',
          queryParameters: {'extraMinutes': extraMinutes},
        ),
      );

  Future<GuardianRule> unlock(String homeId, String ruleId) =>
      _rule(() => _client.post('${_base(homeId)}/$ruleId/unlock'));

  Future<void> delete(String homeId, String ruleId) async {
    try {
      await _client.dio.delete<dynamic>('${_base(homeId)}/$ruleId');
    } on DioException catch (error) {
      throw mapDioException(error);
    }
  }

  Future<List<GuardianLog>> logs(String homeId, String ruleId) async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        '${_base(homeId)}/$ruleId/logs',
      );
      final result = response.data?['result'];
      if (result is! List) return const [];
      return [
        for (final json in result.whereType<Map>())
          GuardianLog.fromJson(Map<String, dynamic>.from(json)),
      ];
    } on DioException catch (error) {
      throw mapDioException(error);
    }
  }

  Future<GuardianRule> _rule(Future<Response<dynamic>> Function() call) async {
    try {
      final response = await call();
      final result = (response.data as Map?)?['result'];
      return GuardianRule.fromJson(Map<String, dynamic>.from(result as Map));
    } on DioException catch (error) {
      throw mapDioException(error);
    }
  }
}
