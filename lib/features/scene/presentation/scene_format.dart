import '../../automation/domain/rule_options.dart' show actionOptions;
import '../domain/scene.dart';

/// Label of an action code as the web action picker shows it ("Bật nguồn", "Đặt độ sáng").
String sceneActionLabel(String code) =>
    actionOptions.where((o) => o.code == code).firstOrNull?.label ?? code;

/// One scene step in words, same output as the web formatSceneAction (sceneActions.ts).
String formatSceneAction(SceneAction action) {
  final label = sceneActionLabel(action.action);
  final value = action.value;
  if (value == null || value == '') return label;
  return switch (action.action) {
    'SET_BRIGHTNESS' || 'SET_SPEED' => '$label: $value%',
    'SET_TEMPERATURE' => '$label: $value°C',
    _ => '$label: $value',
  };
}
