import 'package:flutter_test/flutter_test.dart';
import 'package:syna/features/automation/domain/automation_models.dart';
import 'package:syna/features/guardian/domain/guardian_rule.dart';

void main() {
  test('rule run keeps trigger source and per-step results', () {
    final run = AutomationExecution.fromJson({
      'id': 'e1',
      'ruleId': 'r1',
      'status': 'PARTIAL',
      'triggerSource': 'SENSOR',
      'matchedAt': '2026-12-04T08:00:00Z',
      'resultDetail': [
        {'deviceId': 'd1', 'action': 'TURN_ON', 'success': true},
        {'action': 'DELAY', 'seconds': 30, 'success': false},
      ],
    });
    expect(run.triggerSource, 'SENSOR');
    expect(run.steps, hasLength(2));
    expect(run.steps.first.success, isTrue);
    expect(run.steps.last.seconds, 30);
  });

  test('guardian rule parses status, devices and camera', () {
    final rule = GuardianRule.fromJson({
      'id': 'g1',
      'name': 'TV',
      'targetDevices': [
        {'id': 'd1', 'name': 'Tivi'},
      ],
      'enabled': true,
      'parentAway': false,
      'allowedDurationMinutes': 45,
      'warningMinutesBefore': 5,
      'status': 'LOCKED_OUT',
      'remainingSeconds': 0,
      'autoLockout': true,
    });
    expect(rule.isLocked, isTrue);
    expect(rule.isCounting, isFalse);
    expect(rule.targetDevices.single.name, 'Tivi');
    expect(rule.cameraDeviceId, isNull);
  });
}
