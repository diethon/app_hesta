import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/network_client.dart';
import '../../../core/services/websocket_service.dart';
import '../../authentication/data/auth_providers.dart' show kUseMockData;
import '../../home/data/home_providers.dart';
import '../../notifications/data/notification_providers.dart';
import '../domain/device.dart';
import '../domain/device_repository.dart';
import 'api_device_repository.dart';
import 'mock_device_repository.dart';
import 'models/device_dto.dart';
import '../../../core/refresh/app_data_refresh.dart';

final deviceRepositoryProvider = Provider<DeviceRepository>((ref) {
  if (kUseMockData) {
    return MockDeviceRepository();
  }
  return ApiDeviceRepository(
    ref.watch(cloudApiClientProvider),
    getHomeId: () => ref.read(currentHomeIdProvider),
  );
});

/// Trạng thái realtime của một thiết bị từ topic `/topic/homes/{homeId}/events`.
final deviceStateStreamProvider = StreamProvider.family<Device, String>((
  ref,
  deviceId,
) {
  if (kUseMockData) {
    return const Stream<Device>.empty();
  }
  final homeId = ref.watch(currentHomeIdProvider);
  final webSocketService = ref.watch(webSocketServiceProvider);

  // Backend chỉ phát qua topic của home; subscribe topic lạ bị từ chối và làm rớt cả kết nối STOMP.
  if (homeId == null) {
    return const Stream<Device>.empty();
  }
  return webSocketService
      .subscribeJson('/topic/homes/$homeId/events')
      .where((event) {
        final type = event['type']?.toString();
        if (type != 'DEVICE_STATE_CHANGED' &&
            type != 'SENSOR_READING_UPDATED') {
          return false;
        }
        final evDevId = event['deviceId']?.toString();
        final data = event['data'];
        final dataDevId = data is Map<String, dynamic>
            ? (data['id'] ?? data['deviceId'])?.toString()
            : null;
        return evDevId == deviceId || dataDevId == deviceId;
      })
      .map((event) {
        final data = event['data'];
        if (data is Map<String, dynamic>) {
          return DeviceDto.fromJson(data).toDomain();
        }
        return DeviceDto.fromJson(event).toDomain();
      });
});

final devicesControllerProvider =
    StateNotifierProvider<DevicesController, AsyncValue<List<Device>>>((ref) {
      final homeId = ref.watch(currentHomeIdProvider);
      final controller = DevicesController(
        ref.watch(deviceRepositoryProvider),
        homeId: homeId,
        realtime: kUseMockData ? null : ref.watch(webSocketServiceProvider),
        onCommandError: (message) => ref
            .read(scaffoldMessengerKeyProvider)
            .currentState
            ?.showSnackBar(SnackBar(content: Text(message))),
      )..load();
      return controller;
    });

class DevicesController extends StateNotifier<AsyncValue<List<Device>>>
    implements PullRefreshable {
  @override
  Future<void> pullRefresh() => refresh();

  DevicesController(
    this._repository, {
    this.homeId,
    WebSocketService? realtime,
    this.onCommandError,
  }) : _realtime = realtime,
       super(const AsyncValue.loading());

  /// Báo lỗi lệnh cho người dùng (vd: thiết bị ngoại tuyến) — các nút gọi updateDevice không await.
  final void Function(String message)? onCommandError;

  final DeviceRepository _repository;
  final String? homeId;
  final WebSocketService? _realtime;
  final List<StreamSubscription<Map<String, dynamic>>> _realtimeSubs = [];

  /// Giá trị người dùng vừa ra lệnh nhưng thiết bị chưa xác nhận.
  ///
  /// Sau khi gửi lệnh, backend trả về / phát realtime trạng thái cũ trong
  /// tích tắc (thiết bị chưa kịp báo lại). Nếu áp thẳng trạng thái đó, UI sẽ
  /// nhảy sang màu/độ sáng mới → giật về giá trị cũ → rồi mới về giá trị mới.
  /// Giữ lớp phủ này trong suốt cửa sổ ngắn sau lệnh CUỐI CÙNG — kể cả khi
  /// server đã báo đúng một lần — vì gói trạng thái cũ (GET đọc trước khi DB
  /// commit, realtime đến trễ) vẫn có thể tới sau gói đúng.
  final Map<String, _PendingState> _pending = {};

  /// Áp lớp phủ lệnh đang chờ lên trạng thái server trả về.
  Device _withPending(Device incoming) {
    final pending = _pending[incoming.id];
    if (pending == null) return incoming;
    if (pending.isExpired) {
      _pending.remove(incoming.id);
      return incoming;
    }
    return pending.applyTo(incoming);
  }

  /// Thay một thiết bị trong state (đã áp lớp phủ lệnh đang chờ).
  void _replaceDevice(Device updated) {
    final current = state.valueOrNull ?? const <Device>[];
    final merged = _withPending(updated);
    state = AsyncValue.data([
      for (final device in current) device.id == merged.id ? merged : device,
    ]);
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    await refresh();
  }

  Future<void> refresh() async {
    List<Device> devices;
    try {
      devices = await _repository.getDevices();
    } catch (_) {
      devices = const [];
    }
    if (devices.isEmpty) {
      devices = await MockDeviceRepository().getDevices();
    }
    // The provider may be disposed (logout / home switch) while awaiting.
    if (!mounted) return;
    state = AsyncValue.data([for (final d in devices) _withPending(d)]);
    _subscribeRealtime();
  }

  Future<void> updateDevice(String id, DeviceCommand command) async {
    final before = state.valueOrNull ?? const <Device>[];
    final original = before.where((d) => d.id == id).firstOrNull;

    // Cập nhật lạc quan: UI đổi ngay khi người dùng thao tác.
    final pending = (_pending[id] ?? _PendingState())..merge(command);
    _pending[id] = pending;
    final seq = pending.seq;
    if (original != null) {
      state = AsyncValue.data([
        for (final device in before)
          device.id == id ? pending.applyTo(device) : device,
      ]);
    }

    final Device updated;
    try {
      updated = await _repository.updateDeviceState(id, command);
    } catch (e) {
      if (!mounted) return;
      // Lệnh lỗi (và chưa có lệnh mới hơn): bỏ lớp phủ, trả thiết bị về
      // trạng thái trước đó.
      if (identical(_pending[id], pending) && pending.seq == seq) {
        _pending.remove(id);
        if (original != null) _replaceDevice(original);
      }
      final msg = e.toString().replaceFirst('Exception: ', '');
      onCommandError?.call(
        msg.isEmpty ? 'Không gửi được lệnh tới thiết bị' : msg,
      );
      return;
    }
    if (!mounted) return;
    _replaceDevice(updated);
  }

  Future<Device> updateDeviceConfig(
    String id, {
    String? name,
    String? roomId,
    String? icon,
    double? wattage,
  }) async {
    final updated = await _repository.updateDeviceConfig(
      id,
      name: name,
      roomId: roomId,
      icon: icon,
      wattage: wattage,
    );
    final previous = state.valueOrNull ?? const <Device>[];
    if (!mounted) {
      return updated;
    }
    state = AsyncValue.data([
      for (final device in previous) device.id == id ? updated : device,
    ]);
    return updated;
  }

  Future<void> removeDevice(String id) async {
    await _repository.removeDevice(id);
    final previous = state.valueOrNull ?? const <Device>[];
    if (!mounted) {
      return;
    }
    state = AsyncValue.data([
      for (final device in previous)
        if (device.id != id) device,
    ]);
  }

  Future<void> cancelAutomation(String id, {int minutes = 30}) async {
    final updated = await _repository.cancelDeviceAutomation(
      id,
      minutes: minutes,
    );
    if (!mounted) return;
    _replaceDevice(updated);
  }

  Future<void> extendAutomation(String id, {int minutes = 60}) async {
    final updated = await _repository.extendDeviceAutomation(
      id,
      minutes: minutes,
    );
    if (!mounted) return;
    _replaceDevice(updated);
  }

  Future<void> resumeAutomation(String id) async {
    final updated = await _repository.resumeDeviceAutomation(id);
    if (!mounted) return;
    _replaceDevice(updated);
  }

  Future<List<Map<String, dynamic>>> getOverrideHistory(String id) async {
    return _repository.getDeviceOverrideHistory(id);
  }

  Future<Device> fetchDeviceHealth(String id) async {
    final updated = await _repository.getDeviceHealth(id);
    if (mounted) _replaceDevice(updated);
    return updated;
  }

  Future<DeviceUptimeInfo> getDeviceUptime(String id, {int days = 7}) async {
    final info = await _repository.getDeviceUptime(id, days: days);
    final previous = state.valueOrNull ?? const <Device>[];
    if (mounted && previous.any((d) => d.id == id)) {
      state = AsyncValue.data([
        for (final device in previous)
          device.id == id
              ? device.copyWith(uptimePercent: info.uptimePercent)
              : device,
      ]);
    }
    return info;
  }

  Future<List<Map<String, dynamic>>> getAuditHistory(String id) async {
    return _repository.getDeviceAuditHistory(id);
  }

  Future<String> exportAuditExcel(String id, String deviceName) async {
    return _repository.exportDeviceAuditExcel(id, deviceName);
  }

  Future<String> exportAuditCsv(String id, String deviceName) async {
    return _repository.exportDeviceAuditCsv(id, deviceName);
  }

  /// Đảo trạng thái yêu thích (lưu ở backend, cột `devices.is_favorite`).
  ///
  /// Cập nhật lạc quan để ngôi sao đổi ngay; lỗi thì trả lại như cũ và báo
  /// người dùng. Trả về trạng thái yêu thích sau cùng, `null` nếu thất bại.
  Future<bool?> toggleFavorite(String id) async {
    final original = (state.valueOrNull ?? const <Device>[])
        .where((d) => d.id == id)
        .firstOrNull;
    if (original == null) return null;
    final next = !original.isFavorite;

    _setFavoriteLocally(id, next);
    try {
      final updated = await _repository.setFavorite(id, next);
      if (!mounted) return next;
      _replaceDevice(updated);
      return updated.isFavorite;
    } catch (e) {
      if (!mounted) return null;
      _setFavoriteLocally(id, original.isFavorite);
      final msg = e.toString().replaceFirst('Exception: ', '');
      onCommandError?.call(
        msg.isEmpty ? 'Không cập nhật được thiết bị yêu thích' : msg,
      );
      return null;
    }
  }

  void _setFavoriteLocally(String id, bool favorite) {
    final current = state.valueOrNull ?? const <Device>[];
    state = AsyncValue.data([
      for (final device in current)
        device.id == id ? device.copyWith(isFavorite: favorite) : device,
    ]);
  }

  Future<void> updateDeviceWattage(String id, double wattage) async {
    final updated = await _repository.updateDeviceWattage(id, wattage);
    if (!mounted) return;
    _replaceDevice(updated);
  }

  void detachRoomFromDevices(String deletedRoomId) {
    final previous = state.valueOrNull;
    if (previous == null) {
      return;
    }
    state = AsyncValue.data([
      for (final device in previous)
        device.roomId == deletedRoomId ? device.copyWith(roomId: '') : device,
    ]);
  }

  void applyRoomPowerLocal(String roomId, bool turnOn) {
    final previous = state.valueOrNull;
    if (previous == null) {
      return;
    }
    state = AsyncValue.data([
      for (final device in previous)
        device.roomId == roomId ? device.copyWith(isOn: turnOn) : device,
    ]);
  }

  void _subscribeRealtime() {
    final realtime = _realtime;
    if (realtime == null || state.valueOrNull == null) {
      return;
    }
    for (final subscription in _realtimeSubs) {
      subscription.cancel();
    }
    _realtimeSubs.clear();

    // 1. Topic chuẩn theo kiến trúc backend_hesta: /topic/homes/{homeId}/events
    if (homeId != null) {
      _realtimeSubs.add(
        realtime.subscribeJson('/topic/homes/$homeId/events').listen((event) {
          final type = event['type']?.toString();
          final data = event['data'];
          if (data is! Map<String, dynamic>) return;

          if (type == 'SENSOR_READING_UPDATED') {
            _applySensorReadingUpdate(data);
          } else if (type == 'DEVICE_STATE_CHANGED') {
            _applyRealtimeUpdate(data);
          }
        }),
      );
    }
  }

  void _applySensorReadingUpdate(Map<String, dynamic> data) {
    final devices = state.valueOrNull;
    if (devices == null) return;
    final devId = (data['deviceId'] ?? data['id'])?.toString();
    if (devId == null) return;

    final metricType = data['metricType']?.toString().toUpperCase();
    final value = (data['latestValue'] ?? data['value'] as num?)?.round();
    if (value == null) return;

    final isTemp = metricType == 'TEMPERATURE' || metricType == 'TEMP';
    final isHumid = metricType == 'HUMIDITY' || metricType == 'HUMID';

    state = AsyncValue.data([
      for (final device in devices)
        if (device.id == devId)
          device.copyWith(
            temperature: isTemp ? value : device.temperature,
            humidity: isHumid ? value : device.humidity,
          )
        else
          device,
    ]);
  }

  void _applyRealtimeUpdate(Map<String, dynamic> json) {
    final devices = state.valueOrNull;
    if (devices == null) {
      return;
    }
    final Device updated;
    try {
      updated = DeviceDto.fromJson(json).toDomain();
    } catch (_) {
      return;
    }
    state = AsyncValue.data([
      for (final device in devices)
        if (device.id == updated.id)
          _withPending(
            device.copyWith(
              status: updated.status,
              isOn: updated.isOn,
              brightness: updated.brightness ?? device.brightness,
              temperature: updated.temperature ?? device.temperature,
              humidity: updated.humidity ?? device.humidity,
              energyWatts: updated.energyWatts ?? device.energyWatts,
              r: updated.r ?? device.r,
              g: updated.g ?? device.g,
              b: updated.b ?? device.b,
              acMode: updated.acMode ?? device.acMode,
              acFan: updated.acFan ?? device.acFan,
              acSwing: updated.acSwing ?? device.acSwing,
              timerEnabled: updated.timerEnabled ?? device.timerEnabled,
              timerHour: updated.timerHour ?? device.timerHour,
              timerHalfHour: updated.timerHalfHour ?? device.timerHalfHour,
              gateState: updated.gateState ?? device.gateState,
            ),
          )
        else
          device,
    ]);
  }

  @override
  void dispose() {
    for (final subscription in _realtimeSubs) {
      subscription.cancel();
    }
    _realtimeSubs.clear();
    super.dispose();
  }
}

/// Các trường đã ra lệnh nhưng chưa được thiết bị xác nhận.
class _PendingState {
  static const _ttl = Duration(seconds: 4);

  /// Tăng mỗi lần có lệnh mới — để lệnh cũ lỗi không ghi đè lệnh mới.
  int seq = 0;

  bool? isOn;
  int? brightness;
  int? temperature;
  int? r;
  int? g;
  int? b;
  String? acMode;
  String? acFan;
  bool? acSwing;
  DateTime _expiresAt = DateTime.now().add(_ttl);

  bool get isExpired => DateTime.now().isAfter(_expiresAt);

  void merge(DeviceCommand command) {
    isOn = command.isOn ?? isOn;
    brightness = command.brightness ?? brightness;
    temperature = command.temperature ?? temperature;
    r = command.r ?? r;
    g = command.g ?? g;
    b = command.b ?? b;
    acMode = command.mode ?? acMode;
    acFan = command.fan ?? acFan;
    acSwing = command.swing ?? acSwing;
    seq++;
    _expiresAt = DateTime.now().add(_ttl);
  }

  Device applyTo(Device d) => d.copyWith(
    isOn: isOn,
    brightness: brightness,
    temperature: temperature,
    r: r,
    g: g,
    b: b,
    acMode: acMode,
    acFan: acFan,
    acSwing: acSwing,
  );
}
