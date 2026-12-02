import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/config/providers.dart';

/// Cài đặt thông báo của camera Garage (lưu trên máy).
class GarageAlertSettings {
  const GarageAlertSettings({
    this.unknownPlateAlerts = false,
    this.repeatMinutes = 5,
  });

  /// Bật: xe lạ (biển chưa đăng ký) mới hiện thông báo. Tắt: bỏ qua xe lạ.
  final bool unknownPlateAlerts;

  /// Cùng biển số + cùng kết quả (vd. nghi giả mạo) chỉ báo 1 lần trong số phút này.
  final int repeatMinutes;

  Duration get repeatWindow => Duration(minutes: repeatMinutes);

  GarageAlertSettings copyWith({
    bool? unknownPlateAlerts,
    int? repeatMinutes,
  }) => GarageAlertSettings(
    unknownPlateAlerts: unknownPlateAlerts ?? this.unknownPlateAlerts,
    repeatMinutes: repeatMinutes ?? this.repeatMinutes,
  );
}

/// Các lựa chọn "không báo lại trong ... phút".
const garageRepeatMinuteOptions = [1, 5, 10, 30];

final garageAlertSettingsProvider =
    StateNotifierProvider<GarageAlertSettingsController, GarageAlertSettings>(
      (ref) =>
          GarageAlertSettingsController(ref.watch(sharedPreferencesProvider)),
    );

class GarageAlertSettingsController extends StateNotifier<GarageAlertSettings> {
  GarageAlertSettingsController(this._prefs)
    : super(
        GarageAlertSettings(
          unknownPlateAlerts: _prefs.getBool(_unknownKey) ?? false,
          repeatMinutes: _prefs.getInt(_repeatKey) ?? 5,
        ),
      );

  static const _unknownKey = 'garage_alert_unknown_plates';
  static const _repeatKey = 'garage_alert_repeat_minutes';

  final SharedPreferences _prefs;

  Future<void> setUnknownPlateAlerts(bool value) async {
    state = state.copyWith(unknownPlateAlerts: value);
    await _prefs.setBool(_unknownKey, value);
  }

  Future<void> setRepeatMinutes(int minutes) async {
    state = state.copyWith(repeatMinutes: minutes);
    await _prefs.setInt(_repeatKey, minutes);
  }
}
