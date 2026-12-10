import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/providers.dart';
import '../../../core/network/network_client.dart';
import '../data/perception_client.dart';

/// Tách các ảnh JPEG liên tiếp trong luồng MJPEG (multipart/x-mixed-replace) theo dấu bắt đầu (FF D8) và
/// kết thúc (FF D9) — không phụ thuộc header của từng phần.
class MjpegFrameParser {
  final _buffer = BytesBuilder(copy: false);
  Uint8List _pending = Uint8List(0);

  /// Thêm dữ liệu mới, trả về các ảnh trọn vẹn tìm được (có thể rỗng).
  List<Uint8List> add(List<int> chunk) {
    _buffer
      ..add(_pending)
      ..add(chunk);
    final data = _buffer.takeBytes();
    final frames = <Uint8List>[];
    var pos = 0;
    while (true) {
      final start = _find(data, 0xD8, pos);
      if (start < 0) {
        pos = data.isNotEmpty && data.last == 0xFF
            ? data.length - 1
            : data.length;
        break;
      }
      final end = _find(data, 0xD9, start + 2);
      if (end < 0) {
        pos = start;
        break;
      }
      frames.add(Uint8List.sublistView(data, start, end + 2));
      pos = end + 2;
    }
    final rest = data.length - pos;
    // Không giữ rác vô hạn nếu luồng hỏng (ảnh > 4 MB).
    _pending = rest > 4 << 20
        ? Uint8List(0)
        : Uint8List.fromList(Uint8List.sublistView(data, pos));
    return frames;
  }

  /// Kích thước (rộng, cao) đọc từ header SOF của JPEG; null nếu không đọc được.
  static Size? jpegSize(Uint8List data) {
    var i = 2;
    while (i + 9 < data.length) {
      if (data[i] != 0xFF) {
        i++;
        continue;
      }
      final marker = data[i + 1];
      // SOF0..SOF3 (trừ DHT C4, JPG C8, DAC CC).
      if (marker >= 0xC0 &&
          marker <= 0xCF &&
          marker != 0xC4 &&
          marker != 0xC8 &&
          marker != 0xCC) {
        final h = (data[i + 5] << 8) | data[i + 6];
        final w = (data[i + 7] << 8) | data[i + 8];
        return w > 0 && h > 0 ? Size(w.toDouble(), h.toDouble()) : null;
      }
      if (marker == 0xD8 ||
          marker == 0x01 ||
          (marker >= 0xD0 && marker <= 0xD7)) {
        i += 2;
        continue;
      }
      final len = (data[i + 2] << 8) | data[i + 3];
      i += 2 + len;
    }
    return null;
  }

  static int _find(Uint8List data, int marker, int from) {
    for (var i = from; i < data.length - 1; i++) {
      if (data[i] == 0xFF && data[i + 1] == marker) return i;
    }
    return -1;
  }
}

/// Hiển thị hình camera của perception service (camera chạy trong app). Mất kết nối thì tự nối lại.
///
/// [url] là địa chỉ MJPEG `.../cameras/{key}/stream`. Ưu tiên WebSocket `.../cameras/{key}/ws`: server chỉ gửi
/// khung mới nhất sau khi app báo đã nhận khung trước, nên mạng chậm (4G, Wi-Fi yếu) chỉ giảm số hình/giây chứ
/// không làm hình trễ dần vài giây như MJPEG. Server cũ chưa có `/ws` thì dùng MJPEG như trước.
class MjpegView extends ConsumerStatefulWidget {
  const MjpegView({
    required this.url,
    this.fit = BoxFit.contain,
    this.placeholder,
    this.onFrameSize,
    this.sendPerceptionAuth = true,
    this.sendBackendAuth = false,
    super.key,
  });

  /// Gọi khi kích thước khung hình đổi (VD đổi camera 640x480 -> 848x480).
  final ValueChanged<Size>? onFrameSize;

  final String url;
  final BoxFit fit;
  final Widget? placeholder;
  final bool sendPerceptionAuth;
  final bool sendBackendAuth;

  @override
  ConsumerState<MjpegView> createState() => _MjpegViewState();
}

class _MjpegViewState extends ConsumerState<MjpegView> {
  HttpClient? _client;
  WebSocket? _ws;
  StreamSubscription<dynamic>? _sub;
  bool _wsUnsupported = false;
  Timer? _retry;
  Uint8List? _frame;
  Size? _size;
  String? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  @override
  void didUpdateWidget(covariant MjpegView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url ||
        oldWidget.sendPerceptionAuth != widget.sendPerceptionAuth ||
        oldWidget.sendBackendAuth != widget.sendBackendAuth) {
      _frame = null;
      _size = null;
      _error = null;
      _wsUnsupported = false;
      _connect();
    }
  }

  static Uri? _wsUri(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.path.endsWith('/stream')) return null;
    final base = uri.path.substring(0, uri.path.length - '/stream'.length);
    return uri.replace(
      scheme: uri.scheme == 'https' ? 'wss' : 'ws',
      path: '$base/ws',
    );
  }

  void _showFrame(int gen, Uint8List frame) {
    if (!mounted || gen != _generation) return;
    final size = MjpegFrameParser.jpegSize(frame);
    if (size != null && size != _size) {
      _size = size;
      widget.onFrameSize?.call(size);
    }
    setState(() {
      _frame = frame;
      _error = null;
    });
  }

  Future<void> _connect() async {
    final gen = ++_generation;
    _close();
    if (widget.url.isEmpty) return;
    try {
      final uri = Uri.parse(widget.url);
      final headers = await _streamHeaders(uri);
      if (gen != _generation) return;
      final wsUri = _wsUnsupported ? null : _wsUri(widget.url);
      if (wsUri != null) {
        try {
          await _connectWs(gen, wsUri, headers);
          return;
        } on WebSocketException {
          // Không nâng cấp được lên WebSocket: thử MJPEG; MJPEG chạy được = server chưa có /ws.
        } on TimeoutException {
          // như trên
        }
        if (gen != _generation) return;
      }
      await _connectMjpeg(gen, uri, headers);
      if (wsUri != null) _wsUnsupported = true;
    } catch (e) {
      _scheduleRetry(gen, e);
    }
  }

  Future<Map<String, String>> _streamHeaders(Uri uri) async {
    if (widget.sendBackendAuth) {
      final environment = ref.read(appEnvironmentProvider);
      if (environment.localFallCameraBaseUrl != null) return const {};
      return ref.read(cloudApiClientProvider).streamHeaders(uri);
    }
    if (widget.sendPerceptionAuth) {
      return ref.read(perceptionClientProvider).streamHeaders();
    }
    return const {};
  }

  Future<void> _connectWs(int gen, Uri uri, Map<String, String> headers) async {
    final ws = await WebSocket.connect(
      uri.toString(),
      headers: headers,
    ).timeout(const Duration(seconds: 8));
    if (gen != _generation) {
      unawaited(ws.close());
      return;
    }
    ws.pingInterval = const Duration(seconds: 15);
    _ws = ws;
    _sub = ws.listen(
      (data) {
        if (data is! List<int>) return;
        final frame = data is Uint8List ? data : Uint8List.fromList(data);
        _showFrame(gen, frame);
        // Báo đã nhận -> server gửi khung mới nhất tiếp theo.
        if (gen == _generation) ws.add('1');
      },
      onError: (Object e) => _scheduleRetry(gen, e),
      onDone: () => _scheduleRetry(gen, 'Mất kết nối'),
      cancelOnError: true,
    );
  }

  Future<void> _connectMjpeg(
    int gen,
    Uri uri,
    Map<String, String> headers,
  ) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    _client = client;
    final req = await client.getUrl(uri);
    if (widget.sendBackendAuth) req.followRedirects = false;
    headers.forEach(req.headers.set);
    final res = await req.close();
    if (gen != _generation) return;
    if (res.statusCode != 200) {
      throw HttpException('HTTP ${res.statusCode}');
    }
    final parser = MjpegFrameParser();
    _sub = res.listen(
      (chunk) {
        final frames = parser.add(chunk);
        if (frames.isNotEmpty) _showFrame(gen, frames.last);
      },
      onError: (Object e) => _scheduleRetry(gen, e),
      onDone: () => _scheduleRetry(gen, 'Mất kết nối'),
      cancelOnError: true,
    );
  }

  void _scheduleRetry(int gen, Object error) {
    if (!mounted || gen != _generation) return;
    setState(() {
      if (widget.sendBackendAuth) _frame = null;
      _error = 'Đang kết nối lại camera...';
    });
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 2), () {
      if (mounted && gen == _generation) _connect();
    });
  }

  void _close() {
    _retry?.cancel();
    _sub?.cancel();
    _sub = null;
    _ws?.close();
    _ws = null;
    _client?.close(force: true);
    _client = null;
  }

  @override
  void dispose() {
    _generation++;
    _close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frame;
    if (frame == null) {
      return widget.placeholder ??
          ColoredBox(
            color: Colors.black,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white54,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _error ?? 'Đang mở camera...',
                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                ],
              ),
            ),
          );
    }
    return ColoredBox(
      color: Colors.black,
      child: Image.memory(
        frame,
        fit: widget.fit,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}
