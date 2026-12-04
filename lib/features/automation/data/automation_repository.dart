import '../../../core/network/network_client.dart';
import '../domain/automation_models.dart';

class AutomationRepository {
  AutomationRepository({required this.client});

  final NetworkClient client;

  Future<List<AutomationRule>> getRules(String homeId) async {
    final response = await client.get<dynamic>(
      '/api/v1/homes/$homeId/automation-rules',
    );
    final list = _extractList(response.data);
    return list
        .whereType<Map>()
        .map((m) => AutomationRule.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<AutomationRule> getRule(String homeId, String ruleId) async {
    final response = await client.get<dynamic>(
      '/api/v1/homes/$homeId/automation-rules/$ruleId',
    );
    return AutomationRule.fromJson(_extractMap(response.data));
  }

  Future<AutomationRule> createRule(
    String homeId, {
    required String name,
    String? description,
    required String triggerType,
    required bool enabled,
    required List<RuleCondition> conditions,
    required List<RuleAction> actions,
    List<Map<String, dynamic>>? schedules,
    int holdSeconds = 0,
  }) async {
    final response = await client.post<dynamic>(
      '/api/v1/homes/$homeId/automation-rules',
      data: _newRulePayload(
        name: name,
        description: description,
        triggerType: triggerType,
        enabled: enabled,
        conditions: conditions,
        actions: actions,
        schedules: schedules,
        holdSeconds: holdSeconds,
      ),
    );
    return AutomationRule.fromJson(_extractMap(response.data));
  }

  Map<String, dynamic> _newRulePayload({
    required String name,
    String? description,
    required String triggerType,
    required bool enabled,
    required List<RuleCondition> conditions,
    required List<RuleAction> actions,
    List<Map<String, dynamic>>? schedules,
    int holdSeconds = 0,
  }) => {
    'name': name,
    if (description != null) 'description': description,
    'triggerType': triggerType,
    'enabled': enabled,
    'conditions': conditions.map((c) => c.toJson()).toList(),
    'actions': actions.map((a) => a.toJson()).toList(),
    'holdSeconds': holdSeconds,
    // All times of a SCHEDULE rule (replaces the saved ones); at least one must be active.
    if (schedules != null) 'schedules': schedules,
  };

  /// Accepts a pending recommendation with the rule the user edited (web `approveWithRule`).
  Future<void> approveRecommendation(
    String homeId,
    String recommendationId, {
    required String name,
    String? description,
    required String triggerType,
    required bool enabled,
    required List<RuleCondition> conditions,
    required List<RuleAction> actions,
    List<Map<String, dynamic>>? schedules,
    int holdSeconds = 0,
  }) async {
    await client.post<dynamic>(
      '/api/v1/homes/$homeId/recommendations/$recommendationId/approve',
      data: _newRulePayload(
        name: name,
        description: description,
        triggerType: triggerType,
        enabled: enabled,
        conditions: conditions,
        actions: actions,
        schedules: schedules,
        holdSeconds: holdSeconds,
      ),
    );
  }

  Future<AutomationRule> updateRule(
    String homeId,
    String ruleId, {
    required String name,
    String? description,
    required String triggerType,
    required bool enabled,
    required List<RuleCondition> conditions,
    required List<RuleAction> actions,
    List<Map<String, dynamic>>? schedules,
    int holdSeconds = 0,
  }) async {
    final payload = {
      'name': name,
      'description': description,
      'triggerType': triggerType,
      'enabled': enabled,
      'conditions': conditions.map((c) => c.toJson()).toList(),
      'actions': actions.map((a) => a.toJson()).toList(),
      'holdSeconds': holdSeconds,
      // All times of a SCHEDULE rule (replaces the saved ones); at least one must be active.
      if (schedules != null) 'schedules': schedules,
    };

    final response = await client.put<dynamic>(
      '/api/v1/homes/$homeId/automation-rules/$ruleId',
      data: payload,
    );
    return AutomationRule.fromJson(_extractMap(response.data));
  }

  Future<AutomationRule> setEnabled(
    String homeId,
    String ruleId,
    bool enabled,
  ) async {
    final response = await client.dio.patch<dynamic>(
      '/api/v1/homes/$homeId/automation-rules/$ruleId/enabled',
      queryParameters: {'enabled': enabled},
    );
    return AutomationRule.fromJson(_extractMap(response.data));
  }

  /// Adds one time to a rule already saved as SCHEDULE, keeping its other times.
  Future<void> addSchedule(
    String homeId,
    String ruleId,
    Map<String, dynamic> schedule,
  ) async {
    await client.post<dynamic>(
      '/api/v1/homes/$homeId/automation-rules/$ruleId/schedules',
      data: schedule,
    );
  }

  Future<List<RuleSchedule>> getSchedules(String homeId, String ruleId) async {
    final response = await client.get<dynamic>(
      '/api/v1/homes/$homeId/automation-rules/$ruleId/schedules',
    );
    return _extractList(response.data)
        .whereType<Map>()
        .map((m) => RuleSchedule.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<void> deleteRule(String homeId, String ruleId) async {
    await client.dio.delete<dynamic>(
      '/api/v1/homes/$homeId/automation-rules/$ruleId',
    );
  }

  Future<List<AutomationExecution>> getExecutions(
    String homeId,
    String ruleId,
  ) async {
    final response = await client.get<dynamic>(
      '/api/v1/homes/$homeId/automation-rules/$ruleId/executions',
    );
    final list = _extractList(response.data);
    return list
        .whereType<Map>()
        .map((m) => AutomationExecution.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  List<dynamic> _extractList(dynamic body) {
    if (body is Map) {
      final result = body['result'] ?? body['data'];
      if (result is List) return result;
    } else if (body is List) {
      return body;
    }
    return const [];
  }

  Map<String, dynamic> _extractMap(dynamic body) {
    if (body is Map) {
      final result = body['result'] ?? body['data'];
      if (result is Map) return Map<String, dynamic>.from(result);
      return Map<String, dynamic>.from(body);
    }
    return <String, dynamic>{};
  }
}
