import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/network_client.dart';
import '../../authentication/data/auth_providers.dart' show kUseMockData;
import '../../home/data/home_providers.dart';
import '../domain/gesture_models.dart';
import '../domain/gesture_repository.dart';
import 'api_gesture_repository.dart';
import 'mock_gesture_repository.dart';
import '../../../core/refresh/app_data_refresh.dart';

final gestureRepositoryProvider = Provider<GestureRepository>((ref) {
  if (kUseMockData) {
    return MockGestureRepository();
  }
  return ApiGestureRepository(ref.watch(cloudApiClientProvider));
});

String targetKindOf(String action) => switch (action) {
  GestureShortcutAction.selectDevice => GestureTargetKind.device,
  GestureShortcutAction.runScene => GestureTargetKind.scene,
  _ => GestureTargetKind.group,
};

@immutable
class GestureSettingsState {
  const GestureSettingsState({
    this.catalog,
    this.home,
    this.targets = const GestureTargets(),
    this.settings = const GestureSettings(),
    this.isLoading = false,
    this.isSaving = false,
    this.errorMessage,
  });

  final GestureCatalog? catalog;
  final HomeGestureShortcuts? home;
  final GestureTargets targets;
  final GestureSettings settings;
  final bool isLoading;
  final bool isSaving;
  final String? errorMessage;

  bool get canEdit => home?.canEdit ?? false;

  List<GestureShortcut> get shortcuts => home?.shortcuts ?? const [];

  GestureShortcut? shortcutFor(String action, String target) {
    for (final s in shortcuts) {
      if (s.sameTarget(action, target)) return s;
    }
    return null;
  }

  int countFor(String action) =>
      shortcuts.where((s) => s.action == action).length;

  /// "Dấu Rock · tay trái" for a shortcut.
  String describe(GestureShortcut shortcut) =>
      catalog?.describeGesture(shortcut.hand, shortcut.gesture) ??
      shortcut.gesture;

  String targetNameOf(GestureShortcut s) =>
      s.targetName ??
      targets.nameOf(targetKindOf(s.action), s.target) ??
      'không còn tồn tại';

  /// Devices of the same gesture type as [device] (itself included).
  List<GestureDeviceTarget> sameTypeAs(GestureDeviceTarget device) => targets
      .devices
      .where((d) => d.gestureType == device.gestureType)
      .toList();

  /// Gesture control can be switched on / off per device only for types with 2 or more devices.
  bool canToggleGesture(GestureDeviceTarget device) =>
      sameTypeAs(device).length >= 2;

  /// Why [device] cannot be switched off (the last enabled device of its type); null = it can.
  String? disableBlockedReason(GestureDeviceTarget device) {
    if (!device.gestureEnabled) return null;
    final othersEnabled = sameTypeAs(
      device,
    ).where((d) => d.id != device.id && d.gestureEnabled);
    if (othersEnabled.isEmpty) {
      final type = catalog?.deviceTypeName(device.gestureType).toLowerCase();
      return 'Phải giữ ít nhất một ${type ?? 'thiết bị'} được điều khiển bằng cử chỉ';
    }
    return null;
  }

  /// Default gesture text for a device reachable with the default gestures.
  String? defaultGestureFor(GestureDeviceTarget device) {
    if (!device.defaultDevice || !device.gestureEnabled) return null;
    final select = catalog?.selectLabel(device.gestureType);
    if (select == null) return null;
    final sameType = sameTypeAs(device).where((d) => d.gestureEnabled);
    if (device.gestureType == 'LIGHT' && sameType.length > 1) {
      return '$select · tay phải hình chữ L để đổi đèn';
    }
    return select;
  }

  /// Why [hand]:[gesture] cannot be used for the shortcut of ([action], [target]); null = usable.
  String? blockedReason(
    String hand,
    String gesture, {
    String? action,
    String? target,
  }) {
    final catalog = this.catalog;
    if (catalog == null) return 'Chưa tải danh mục cử chỉ';
    bool isEditing(GestureShortcut s) =>
        action != null && target != null && s.sameTarget(action, target);
    final others = shortcuts.where((s) => !isEditing(s)).toList();

    String? single(String hand, String code) {
      final g = catalog.gesture(code);
      if (g == null) return 'Không có trong danh mục';
      if (g.reserved) return 'Cử chỉ hệ thống';
      if (catalog.defaultGestureKeys.contains(gestureKey(hand, code))) {
        return _defaultUse(catalog, hand, code);
      }
      return null;
    }

    if (hand == kHandCombo) {
      final parts = splitCombo(gesture);
      if (parts == null) return 'Chưa chọn đủ hai cử chỉ';
      final reason =
          single(kHandLeft, parts.$1) ?? single(kHandRight, parts.$2);
      if (reason != null) return reason;
      for (final s in others) {
        if (s.key == gestureKey(kHandLeft, parts.$1) ||
            s.key == gestureKey(kHandRight, parts.$2)) {
          return 'Một cử chỉ đã là phím tắt của ${targetNameOf(s)}';
        }
      }
    } else {
      final reason = single(hand, gesture);
      if (reason != null) return reason;
      for (final s in others) {
        final parts = s.hand == kHandCombo ? splitCombo(s.gesture) : null;
        if (parts == null) continue;
        if ((hand == kHandLeft && parts.$1 == gesture) ||
            (hand == kHandRight && parts.$2 == gesture)) {
          return 'Đã dùng trong cử chỉ kết hợp của ${targetNameOf(s)}';
        }
      }
    }
    final key = gestureKey(hand, gesture);
    for (final s in others) {
      if (s.key == key) return 'Đang dùng cho ${targetNameOf(s)}';
    }
    return null;
  }

  static String _defaultUse(GestureCatalog catalog, String hand, String code) {
    for (final d in catalog.defaults) {
      if (d.hand == hand && d.gesture == code && d.action == 'SELECT_TYPE') {
        return 'Mặc định: chọn ${catalog.deviceTypeName(d.target ?? '')}';
      }
    }
    if (code == 'MOVE_UP' || code == 'MOVE_DOWN') {
      return 'Mặc định: chỉnh độ sáng';
    }
    if (hand == kHandLeft && code == 'SHAKA') {
      return 'Mặc định: 2 tay SHAKA để bật/tắt điều khiển cử chỉ';
    }
    return 'Mặc định: điều khiển thiết bị';
  }

  GestureSettingsState copyWith({
    GestureCatalog? catalog,
    HomeGestureShortcuts? home,
    GestureTargets? targets,
    GestureSettings? settings,
    bool? isLoading,
    bool? isSaving,
    String? errorMessage,
    bool clearError = false,
  }) {
    return GestureSettingsState(
      catalog: catalog ?? this.catalog,
      home: home ?? this.home,
      targets: targets ?? this.targets,
      settings: settings ?? this.settings,
      isLoading: isLoading ?? this.isLoading,
      isSaving: isSaving ?? this.isSaving,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class GestureSettingsController extends StateNotifier<GestureSettingsState>
    implements PullRefreshable {
  @override
  Future<void> pullRefresh() => load();

  GestureSettingsController(this._repository, this._homeId)
    : super(const GestureSettingsState()) {
    load();
  }

  final GestureRepository _repository;
  final String? _homeId;

  Future<void> load() async {
    final homeId = _homeId;
    if (homeId == null) {
      state = state.copyWith(errorMessage: 'Chưa có nhà nào được chọn.');
      return;
    }
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final results = await Future.wait([
        _repository.getCatalog(),
        _repository.getShortcuts(homeId),
        _repository.getTargets(homeId),
      ]);
      state = state.copyWith(
        catalog: results[0] as GestureCatalog,
        home: results[1] as HomeGestureShortcuts,
        targets: results[2] as GestureTargets,
        settings: await _loadSettings(homeId),
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  /// Older backend without gesture settings: keep the defaults instead of failing the whole screen.
  Future<GestureSettings> _loadSettings(String homeId) async {
    try {
      return await _repository.getSettings(homeId);
    } catch (_) {
      return state.settings;
    }
  }

  void clearError() => state = state.copyWith(clearError: true);

  /// After how many seconds without a gesture the control goes back to "not activated" (0 = never).
  Future<bool> setIdleTimeout(int seconds) =>
      _saveSettings(idleTimeoutSeconds: seconds);

  /// Speaker announcements of the gesture camera on / off (gestures only, not the voice assistant).
  Future<bool> setSpeakerAnnouncements(bool enabled) =>
      _saveSettings(speakerAnnouncements: enabled);

  /// true = gesture control starts only after both hands show SHAKA; false = always on (no idle timeout).
  Future<bool> setRequireActivation(bool required) =>
      _saveSettings(requireActivation: required);

  /// Turns gesture control on / off for one device. The backend may drop shortcuts of devices that are
  /// no longer reachable by a shortcut, so the shortcuts and targets are reloaded.
  Future<bool> setDeviceGestureEnabled(String deviceId, bool enabled) {
    final disabled = {
      for (final d in state.targets.devices)
        if (!d.gestureEnabled) d.id,
    };
    if (enabled) {
      disabled.remove(deviceId);
    } else {
      disabled.add(deviceId);
    }
    return _saveSettings(disabledDeviceIds: disabled);
  }

  Future<bool> _saveSettings({
    int? idleTimeoutSeconds,
    Set<String>? disabledDeviceIds,
    bool? speakerAnnouncements,
    bool? requireActivation,
  }) async {
    final homeId = _homeId;
    if (homeId == null || !state.canEdit) return false;
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      final settings = await _repository.saveSettings(
        homeId: homeId,
        idleTimeoutSeconds: idleTimeoutSeconds,
        disabledDeviceIds: disabledDeviceIds,
        speakerAnnouncements: speakerAnnouncements,
        requireActivation: requireActivation,
      );
      if (disabledDeviceIds == null) {
        state = state.copyWith(settings: settings, isSaving: false);
        return true;
      }
      final results = await Future.wait([
        _repository.getShortcuts(homeId),
        _repository.getTargets(homeId),
      ]);
      state = state.copyWith(
        settings: settings,
        home: results[0] as HomeGestureShortcuts,
        targets: results[1] as GestureTargets,
        isSaving: false,
      );
      return true;
    } catch (e) {
      state = state.copyWith(isSaving: false, errorMessage: e.toString());
      return false;
    }
  }

  /// Gives ([action], [target]) the gesture [hand]:[gesture], replacing its previous gesture.
  Future<bool> assign({
    required String action,
    required String target,
    required String hand,
    required String gesture,
  }) {
    final list = [
      for (final s in state.shortcuts)
        if (!s.sameTarget(action, target)) s,
      GestureShortcut(
        hand: hand,
        gesture: gesture,
        action: action,
        target: target,
      ),
    ];
    return _save(list);
  }

  Future<bool> remove(String action, String target) => _save([
    for (final s in state.shortcuts)
      if (!s.sameTarget(action, target)) s,
  ]);

  Future<bool> resetAll() async {
    final homeId = _homeId;
    if (homeId == null || !state.canEdit) return false;
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      final home = await _repository.resetShortcuts(homeId);
      state = state.copyWith(home: home, isSaving: false);
      return true;
    } catch (e) {
      state = state.copyWith(isSaving: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<bool> _save(List<GestureShortcut> shortcuts) async {
    final homeId = _homeId;
    if (homeId == null || !state.canEdit) return false;
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      final home = await _repository.saveShortcuts(
        homeId: homeId,
        shortcuts: shortcuts,
      );
      state = state.copyWith(home: home, isSaving: false);
      return true;
    } catch (e) {
      state = state.copyWith(isSaving: false, errorMessage: e.toString());
      return false;
    }
  }
}

final gestureSettingsControllerProvider =
    StateNotifierProvider.autoDispose<
      GestureSettingsController,
      GestureSettingsState
    >((ref) {
      return GestureSettingsController(
        ref.watch(gestureRepositoryProvider),
        ref.watch(currentHomeIdProvider),
      );
    });
