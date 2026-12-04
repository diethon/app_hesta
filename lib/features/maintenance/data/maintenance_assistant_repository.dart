import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/error_mapper.dart';
import '../../../core/network/network_client.dart';
import '../domain/maintenance_assistant.dart';
import '../domain/maintenance_ticket.dart';

final maintenanceAssistantRepositoryProvider =
    Provider<MaintenanceAssistantRepository>(
      (ref) =>
          MaintenanceAssistantRepository(ref.watch(cloudApiClientProvider)),
    );

/// Trợ lý chẩn đoán bảo trì — cùng endpoint với web
/// (`frontend_hesta/src/services/maintenanceApi.ts`).
class MaintenanceAssistantRepository {
  MaintenanceAssistantRepository(this._client);

  final NetworkClient _client;

  String _base(String homeId) =>
      '/api/v1/homes/$homeId/maintenance-assistant/conversations';

  /// Cuộc trò chuyện đang mở (nếu có) để tiếp tục.
  Future<AssistantConversation?> active(String homeId) => _guard(() async {
    try {
      final response = await _client.get<dynamic>('${_base(homeId)}/active');
      final result = _result(response.data);
      return result is Map
          ? AssistantConversation.fromJson(Map<String, dynamic>.from(result))
          : null;
    } on DioException catch (e) {
      if (e.response?.statusCode == 404 || e.response?.statusCode == 204) {
        return null;
      }
      rethrow;
    }
  });

  Future<AssistantConversation> start(String homeId, {String? deviceId}) =>
      _guard(() async {
        final response = await _client.post<dynamic>(
          _base(homeId),
          data: {'deviceId': ?deviceId},
        );
        return AssistantConversation.fromJson(
          Map<String, dynamic>.from(_result(response.data) as Map),
        );
      });

  Future<AssistantReply> send(
    String homeId,
    String conversationId, {
    required String type,
    required String value,
  }) => _guard(() async {
    final response = await _client.post<dynamic>(
      '${_base(homeId)}/$conversationId/messages',
      data: {'type': type, 'value': value},
    );
    return AssistantReply.fromJson(
      Map<String, dynamic>.from(_result(response.data) as Map),
    );
  });

  Future<AssistantConfirmResult> confirmTicket(
    String homeId,
    String conversationId, {
    required List<TimeSlot> slots,
    String? contactPhone,
    String? editedSummary,
  }) => _guard(() async {
    final response = await _client.post<dynamic>(
      '${_base(homeId)}/$conversationId/confirm-ticket',
      data: {
        'slots': [for (final s in slots) s.toJson()],
        'contactPhone': ?contactPhone,
        'editedSummary': ?editedSummary,
      },
    );
    return AssistantConfirmResult.fromJson(
      Map<String, dynamic>.from(_result(response.data) as Map),
    );
  });

  Future<void> abandon(String homeId, String conversationId) => _guard(
    () => _client.post<dynamic>('${_base(homeId)}/$conversationId/abandon'),
  );

  Future<void> feedback(
    String homeId,
    String conversationId,
    int rating, {
    String? note,
  }) => _guard(
    () => _client.post<dynamic>(
      '${_base(homeId)}/$conversationId/feedback',
      data: {'rating': rating, 'note': ?note},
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
