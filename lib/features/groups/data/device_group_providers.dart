import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/network_client.dart';
import '../../../core/refresh/app_data_refresh.dart';
import '../../authentication/data/auth_providers.dart' show kUseMockData;
import '../../automation/data/automation_providers.dart'
    show automationGroupsProvider;
import '../../devices/data/device_providers.dart' show devicesControllerProvider;
import '../../home/data/home_providers.dart';
import '../domain/device_group.dart';
import '../domain/device_group_capabilities.dart';
import '../domain/device_group_repository.dart';
import 'api_device_group_repository.dart';
import 'mock_device_group_repository.dart';

final deviceGroupRepositoryProvider = Provider<DeviceGroupRepository>((ref) {
  if (kUseMockData) {
    return MockDeviceGroupRepository();
  }
  return ApiDeviceGroupRepository(ref.watch(cloudApiClientProvider));
});

class DeviceGroupsState {
  const DeviceGroupsState({
    this.groups = const [],
    this.isLoading = false,
    this.errorMessage,
  });

  final List<DeviceGroup> groups;
  final bool isLoading;
  final String? errorMessage;

  DeviceGroupsState copyWith({
    List<DeviceGroup>? groups,
    bool? isLoading,
    String? errorMessage,
  }) {
    return DeviceGroupsState(
      groups: groups ?? this.groups,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
    );
  }
}

class DeviceGroupsController extends StateNotifier<DeviceGroupsState>
    implements PullRefreshable {
  @override
  Future<void> pullRefresh() => loadGroups();

  DeviceGroupsController(this._repository, this._ref)
    : super(const DeviceGroupsState()) {
    loadGroups();
  }

  final DeviceGroupRepository _repository;
  final Ref _ref;
  final Map<String, Timer> _debounceTimers = {};
  final Map<String, Timer> _feedbackTimers = {};
  bool _disposed = false;

  String get _currentHomeId =>
      _ref.read(currentHomeIdProvider) ?? 'home-mock-1';

  Future<void> loadGroups() async {
    // Chưa biết nhà hiện tại (my-homes chưa tải xong / lỗi): không gọi API với
    // id giả, vì server trả 401 và làm app tưởng phiên đã hết hạn.
    if (!kUseMockData && _ref.read(currentHomeIdProvider) == null) {
      if (!_disposed) {
        state = state.copyWith(isLoading: false);
      }
      return;
    }
    if (!_disposed) {
      state = state.copyWith(isLoading: true, errorMessage: null);
    }
    try {
      final groups = await _repository.getGroups(_currentHomeId);
      if (!_disposed) {
        state = state.copyWith(groups: groups, isLoading: false);
      }
    } catch (e) {
      if (!_disposed) {
        state = state.copyWith(
          groups: const [],
          isLoading: false,
          errorMessage: 'Không thể tải danh sách nhóm: $e',
        );
      }
    }
  }

  Future<bool> createGroup({
    required String name,
    required List<String> deviceIds,
    String? icon,
  }) async {
    try {
      final newGroup = await _repository.createGroup(
        homeId: _currentHomeId,
        name: name,
        deviceIds: deviceIds,
        icon: icon,
      );
      if (!_disposed) {
        state = state.copyWith(groups: [...state.groups, newGroup]);
        _invalidateAutomationGroups();
      }
      return true;
    } catch (e) {
      if (!_disposed) {
        state = state.copyWith(errorMessage: 'Lỗi tạo nhóm: $e');
      }
      return false;
    }
  }

  Future<bool> updateGroup({
    required String groupId,
    required String name,
    required List<String> deviceIds,
    String? icon,
  }) async {
    try {
      final updated = await _repository.updateGroup(
        groupId: groupId,
        name: name,
        deviceIds: deviceIds,
        icon: icon,
      );
      if (!_disposed) {
        state = state.copyWith(
          groups: [
            for (final group in state.groups)
              group.id == groupId ? updated : group,
          ],
        );
        _invalidateAutomationGroups();
      }
      return true;
    } catch (e) {
      if (!_disposed) {
        state = state.copyWith(errorMessage: 'Lỗi cập nhật nhóm: $e');
      }
      return false;
    }
  }

  Future<bool> deleteGroup(String groupId) async {
    _debounceTimers.remove(groupId)?.cancel();
    _feedbackTimers.remove(groupId)?.cancel();

    try {
      await _repository.deleteGroup(groupId);
      if (!_disposed) {
        state = state.copyWith(
          groups: state.groups.where((g) => g.id != groupId).toList(),
        );
        _invalidateAutomationGroups();
      }
      return true;
    } catch (e) {
      if (!_disposed) {
        state = state.copyWith(errorMessage: 'Lỗi xóa nhóm: $e');
      }
      return false;
    }
  }

  Future<void> toggleGroupPower(String groupId, bool turnOn) async {
    _debounceTimers.remove(groupId)?.cancel();

    _setGroupExecuting(groupId, true, 'Đang gửi lệnh đồng thời...');
    final action = turnOn ? 'TURN_ON' : 'TURN_OFF';
    try {
      final res = await _repository.sendGroupCommand(
        groupId: groupId,
        action: action,
      );
      final msg = res.isSuccess
          ? '✓ ${res.successCount}/${res.totalDevices} thiết bị thành công'
          : '⚠ 0/${res.totalDevices} thiết bị phản hồi';
      _updateGroupFeedback(groupId, msg, isError: !res.isSuccess);
      _refreshDevices();
    } catch (e) {
      _updateGroupFeedback(groupId, 'Lỗi thực thi lệnh: $e', isError: true);
    } finally {
      _setGroupExecuting(groupId, false, null);
    }
  }

  Future<void> sendGroupAperture(
    String groupId,
    String action,
    String label,
  ) async {
    _debounceTimers.remove(groupId)?.cancel();

    _setGroupExecuting(
      groupId,
      true,
      'Đang gửi lệnh ${label.toLowerCase()}...',
    );
    try {
      final res = await _repository.sendGroupCommand(
        groupId: groupId,
        action: action,
      );
      final msg = res.isSuccess
          ? '✓ $label: ${res.successCount}/${res.totalDevices} thiết bị'
          : '⚠ 0/${res.totalDevices} thiết bị phản hồi';
      _updateGroupFeedback(groupId, msg, isError: !res.isSuccess);
      _refreshDevices();
    } catch (e) {
      _updateGroupFeedback(
        groupId,
        'Lỗi điều khiển cửa/rèm: $e',
        isError: true,
      );
    } finally {
      _setGroupExecuting(groupId, false, null);
    }
  }

  Future<void> setGroupBrightness(
    String groupId,
    int brightness, {
    bool immediate = false,
  }) async {
    final clamped = brightness.clamp(1, 100);
    _updateGroupFields(groupId, (g) => g.copyWith(currentBrightness: clamped));

    _debounceTimers.remove(groupId)?.cancel();

    Future<void> dispatch() async {
      if (_disposed) return;
      _setGroupExecuting(groupId, true, 'Đang chỉnh độ sáng...');
      try {
        final res = await _repository.sendGroupCommand(
          groupId: groupId,
          action: 'SET_BRIGHTNESS',
          parameters: {'brightness': clamped},
        );
        final msg = res.isSuccess
            ? '✓ Độ sáng $clamped% (${res.successCount}/${res.totalDevices})'
            : '⚠ 0/${res.totalDevices} thiết bị cập nhật';
        _updateGroupFeedback(groupId, msg, isError: !res.isSuccess);
        _refreshDevices();
      } catch (e) {
        _updateGroupFeedback(groupId, 'Lỗi độ sáng: $e', isError: true);
      } finally {
        _setGroupExecuting(groupId, false, null);
      }
    }

    if (immediate) {
      await dispatch();
    } else {
      _debounceTimers[groupId] = Timer(
        const Duration(milliseconds: 250),
        dispatch,
      );
    }
  }

  Future<void> setGroupColor(
    String groupId,
    String hex,
    int brightness,
  ) async {
    final color = parseHexColor(hex);
    if (color == null) return;
    final r = (color.r * 255).round().clamp(0, 255);
    final g = (color.g * 255).round().clamp(0, 255);
    final b = (color.b * 255).round().clamp(0, 255);
    final normalizedHex = hex.trim().toLowerCase();

    _updateGroupFields(
      groupId,
      (grp) => grp.copyWith(currentColorHex: normalizedHex),
    );
    _setGroupExecuting(groupId, true, 'Đang đổi màu nhóm...');
    try {
      final res = await _repository.sendGroupCommand(
        groupId: groupId,
        action: 'SET_RGB',
        parameters: {
          'r': r,
          'g': g,
          'b': b,
          'brightness': brightness > 0 ? brightness : 80,
        },
      );
      final msg = res.isSuccess
          ? '✓ Đổi màu (${res.successCount}/${res.totalDevices} đèn)'
          : '⚠ 0/${res.totalDevices} đèn cập nhật màu';
      _updateGroupFeedback(groupId, msg, isError: !res.isSuccess);
      _refreshDevices();
    } catch (e) {
      _updateGroupFeedback(
        groupId,
        'Lỗi khi đổi màu đèn nhóm: $e',
        isError: true,
      );
    } finally {
      _setGroupExecuting(groupId, false, null);
    }
  }

  Future<void> setGroupFanSpeed(String groupId, int speed) async {
    final clamped = speed.clamp(1, 3);
    _updateGroupFields(groupId, (grp) => grp.copyWith(currentFanSpeed: clamped));
    _setGroupExecuting(groupId, true, 'Đang chỉnh tốc độ quạt...');
    try {
      final res = await _repository.sendGroupCommand(
        groupId: groupId,
        action: 'SET_SPEED',
        parameters: {'speed': clamped},
      );
      final msg = res.isSuccess
          ? '✓ Quạt Mức $clamped (${res.successCount}/${res.totalDevices})'
          : '⚠ 0/${res.totalDevices} quạt cập nhật';
      _updateGroupFeedback(groupId, msg, isError: !res.isSuccess);
      _refreshDevices();
    } catch (e) {
      _updateGroupFeedback(
        groupId,
        'Lỗi chỉnh tốc độ quạt: $e',
        isError: true,
      );
    } finally {
      _setGroupExecuting(groupId, false, null);
    }
  }

  Future<void> setGroupAcTemperature(String groupId, int temperature) async {
    final clamped = temperature.clamp(16, 32);
    _updateGroupFields(groupId, (grp) => grp.copyWith(currentAcTemp: clamped));
    _setGroupExecuting(groupId, true, 'Đang chỉnh nhiệt độ...');
    try {
      final res = await _repository.sendGroupCommand(
        groupId: groupId,
        action: 'SET_TEMPERATURE',
        parameters: {'temperature': clamped},
      );
      final msg = res.isSuccess
          ? '✓ Nhiệt độ $clamped°C (${res.successCount}/${res.totalDevices})'
          : '⚠ 0/${res.totalDevices} điều hòa cập nhật';
      _updateGroupFeedback(groupId, msg, isError: !res.isSuccess);
      _refreshDevices();
    } catch (e) {
      _updateGroupFeedback(
        groupId,
        'Lỗi chỉnh nhiệt độ điều hòa: $e',
        isError: true,
      );
    } finally {
      _setGroupExecuting(groupId, false, null);
    }
  }

  Future<void> setGroupAcMode(
    String groupId,
    String mode,
    String label,
  ) async {
    final normalized = mode.trim().toUpperCase();
    _updateGroupFields(groupId, (grp) => grp.copyWith(currentAcMode: normalized));
    _setGroupExecuting(groupId, true, 'Đang chuyển chế độ $label...');
    try {
      final res = await _repository.sendGroupCommand(
        groupId: groupId,
        action: 'SET_MODE',
        parameters: {'mode': normalized},
      );
      final msg = res.isSuccess
          ? '✓ Chế độ $label (${res.successCount}/${res.totalDevices})'
          : '⚠ 0/${res.totalDevices} điều hòa cập nhật';
      _updateGroupFeedback(groupId, msg, isError: !res.isSuccess);
      _refreshDevices();
    } catch (e) {
      _updateGroupFeedback(
        groupId,
        'Lỗi đổi chế độ điều hòa: $e',
        isError: true,
      );
    } finally {
      _setGroupExecuting(groupId, false, null);
    }
  }

  void _updateGroupFields(
    String groupId,
    DeviceGroup Function(DeviceGroup current) updater,
  ) {
    if (_disposed) return;
    final idx = state.groups.indexWhere((g) => g.id == groupId);
    if (idx == -1) return;
    final updatedList = List<DeviceGroup>.from(state.groups);
    updatedList[idx] = updater(updatedList[idx]);
    state = state.copyWith(groups: updatedList);
  }

  void _setGroupExecuting(
    String groupId,
    bool isExecuting,
    String? message,
  ) {
    _updateGroupFields(
      groupId,
      (g) => g.copyWith(
        isExecuting: isExecuting,
        statusMessage: message ?? g.statusMessage,
        statusIsError: message != null ? false : g.statusIsError,
      ),
    );
  }

  void _updateGroupFeedback(
    String groupId,
    String message, {
    bool isError = false,
  }) {
    if (_disposed) return;
    _updateGroupFields(
      groupId,
      (g) => g.copyWith(statusMessage: message, statusIsError: isError),
    );
    _feedbackTimers.remove(groupId)?.cancel();
    _feedbackTimers[groupId] = Timer(const Duration(seconds: 4), () {
      _feedbackTimers.remove(groupId);
      if (_disposed) return;
      final curIdx = state.groups.indexWhere((g) => g.id == groupId);
      if (curIdx != -1 && state.groups[curIdx].statusMessage == message) {
        final clearedList = List<DeviceGroup>.from(state.groups);
        clearedList[curIdx] = clearedList[curIdx].copyWith(
          clearStatusMessage: true,
        );
        state = state.copyWith(groups: clearedList);
      }
    });
  }

  void _refreshDevices() {
    if (kUseMockData || _disposed) return;
    try {
      if (_ref.exists(devicesControllerProvider)) {
        unawaited(_ref.read(devicesControllerProvider.notifier).refresh());
      }
    } catch (_) {
      // Bỏ qua trong môi trường test không khởi tạo controller thiết bị.
    }
  }

  void _invalidateAutomationGroups() {
    if (_disposed) return;
    try {
      if (_ref.exists(automationGroupsProvider)) {
        _ref.invalidate(automationGroupsProvider);
      }
    } catch (_) {
      // Bỏ qua trong môi trường test độc lập.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final timer in _debounceTimers.values) {
      timer.cancel();
    }
    _debounceTimers.clear();
    for (final timer in _feedbackTimers.values) {
      timer.cancel();
    }
    _feedbackTimers.clear();
    super.dispose();
  }
}

final deviceGroupsControllerProvider =
    StateNotifierProvider<DeviceGroupsController, DeviceGroupsState>((ref) {
      final repo = ref.watch(deviceGroupRepositoryProvider);
      // Tải lại khi biết / đổi nhà hiện tại.
      ref.watch(currentHomeIdProvider);
      return DeviceGroupsController(repo, ref);
    });
