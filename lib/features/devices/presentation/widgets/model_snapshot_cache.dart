import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Cache ảnh chụp (nền trong suốt) của mô hình 3D theo từng trạng thái.
///
/// Mỗi WebView model-viewer phải tải + biên dịch ~1 MB JS rồi mới vẽ được,
/// nên một lưới cả chục thẻ 3D hiện ra chậm. Thẻ lưới vốn đứng yên (không
/// xoay, animation đóng băng) nên sau lần render 3D đầu tiên, khung hình
/// được chụp lại bằng chính model-viewer và lưu ở đây:
///
/// - lần sau (cùng model + cùng trạng thái) thẻ hiện NGAY từ cache, không
///   cần tạo WebView;
/// - lưu cả xuống đĩa nên mở lại app vẫn tức thì;
/// - khi trạng thái đổi mà chưa có ảnh, ảnh gần nhất của thiết bị được
///   giữ trên màn trong lúc WebView render trạng thái mới.
abstract final class ModelSnapshotCache {
  /// Tăng khi đổi cách render (camera, ánh sáng, bridge JS…) để bỏ cache cũ.
  // v3: bỏ các ảnh trong suốt (chụp lúc model chưa vẽ) đã lỡ lưu ở v2.
  static const _version = 3;
  static const _maxMemory = 80;

  static final _memory = <String, Uint8List>{}; // LinkedHashMap → LRU
  static final _lastByDevice = <String, Uint8List>{};
  static Future<Directory?>? _dir;

  /// Ảnh chụp trong suốt hoàn toàn (WebView chụp lúc model chưa vẽ xong):
  /// không được lưu, phải chụp lại.
  static Future<bool> isBlank(Uint8List bytes) async {
    if (bytes.length < 200) return true;
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      codec.dispose();
      if (data == null) return false;
      final px = data.lengthInBytes ~/ 4;
      final step = px > 4000 ? px ~/ 4000 : 1;
      var opaque = 0;
      for (var i = 0; i < px; i += step) {
        if (data.getUint8(i * 4 + 3) > 10 && ++opaque >= 8) return false;
      }
      return true;
    } catch (_) {
      return false; // không giải mã được: coi như có hình, giữ hành vi cũ
    }
  }

  /// Khoá ổn định cho một (model, trạng thái) — FNV-1a 64-bit dạng hex.
  static String keyFor(String src, String payload) {
    final input = '$_version|$src|$payload';
    var hash = 0xcbf29ce484222325;
    const prime = 0x100000001b3;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash *= prime; // tràn số 64-bit tự quấn vòng trên VM
    }
    return hash.toUnsigned(64).toRadixString(16).padLeft(16, '0');
  }

  /// Ảnh trong bộ nhớ (đồng bộ — dùng được ngay trong initState / build).
  static Uint8List? memory(String key) {
    final bytes = _memory.remove(key);
    if (bytes != null) _memory[key] = bytes; // đánh dấu vừa dùng (LRU)
    return bytes;
  }

  /// Ảnh gần nhất đã chụp của một thiết bị (bất kể trạng thái).
  static Uint8List? lastFor(String deviceId) => _lastByDevice[deviceId];

  /// Bộ nhớ rồi tới đĩa; null nếu chưa từng chụp.
  static Future<Uint8List?> load(String key) async {
    final hit = memory(key);
    if (hit != null) return hit;
    try {
      final dir = await _directory();
      if (dir == null) return null;
      final file = File('${dir.path}/$key.img');
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      _remember(key, bytes);
      return bytes;
    } catch (e) {
      debugPrint('ModelSnapshotCache.load: $e');
      return null;
    }
  }

  static void store(String key, String deviceId, Uint8List bytes) {
    _remember(key, bytes);
    _lastByDevice[deviceId] = bytes;
    unawaited(_write(key, bytes));
  }

  static void rememberForDevice(String deviceId, Uint8List bytes) =>
      _lastByDevice[deviceId] = bytes;

  static void _remember(String key, Uint8List bytes) {
    _memory.remove(key);
    _memory[key] = bytes;
    while (_memory.length > _maxMemory) {
      _memory.remove(_memory.keys.first);
    }
  }

  static Future<void> _write(String key, Uint8List bytes) async {
    try {
      final dir = await _directory();
      if (dir == null) return;
      await File('${dir.path}/$key.img').writeAsBytes(bytes, flush: true);
    } catch (e) {
      debugPrint('ModelSnapshotCache.write: $e');
    }
  }

  static Future<Directory?> _directory() {
    return _dir ??= () async {
      try {
        final base = await getApplicationSupportDirectory();
        final dir = Directory('${base.path}/model_snapshots');
        if (!await dir.exists()) await dir.create(recursive: true);
        return dir;
      } catch (e) {
        debugPrint('ModelSnapshotCache.dir: $e');
        return null;
      }
    }();
  }
}
