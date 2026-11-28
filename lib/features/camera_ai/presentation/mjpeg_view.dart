import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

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
        pos = data.length;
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

/// Hiển thị luồng MJPEG của perception service (camera chạy trong app). Mất kết nối thì tự nối lại.
class MjpegView extends StatefulWidget {
  const MjpegView({
    required this.url,
    this.fit = BoxFit.contain,
    this.placeholder,
    this.onFrameSize,
    super.key,
  });

  /// Gọi khi kích thước khung hình đổi (VD đổi camera 640x480 -> 848x480).
  final ValueChanged<Size>? onFrameSize;

  final String url;
  final BoxFit fit;
  final Widget? placeholder;

  @override
  State<MjpegView> createState() => _MjpegViewState();
}

class _MjpegViewState extends State<MjpegView> {
  HttpClient? _client;
  StreamSubscription<List<int>>? _sub;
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
    if (oldWidget.url != widget.url) {
      _frame = null;
      _connect();
    }
  }

  Future<void> _connect() async {
    final gen = ++_generation;
    _close();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    _client = client;
    try {
      final req = await client.getUrl(Uri.parse(widget.url));
      final res = await req.close();
      if (gen != _generation) return;
      if (res.statusCode != 200) {
        throw HttpException('HTTP ${res.statusCode}');
      }
      final parser = MjpegFrameParser();
      _sub = res.listen(
        (chunk) {
          final frames = parser.add(chunk);
          if (frames.isNotEmpty && mounted && gen == _generation) {
            final size = MjpegFrameParser.jpegSize(frames.last);
            if (size != null && size != _size) {
              _size = size;
              widget.onFrameSize?.call(size);
            }
            setState(() {
              _frame = frames.last;
              _error = null;
            });
          }
        },
        onError: (Object e) => _scheduleRetry(gen, e),
        onDone: () => _scheduleRetry(gen, 'Mất kết nối'),
        cancelOnError: true,
      );
    } catch (e) {
      _scheduleRetry(gen, e);
    }
  }

  void _scheduleRetry(int gen, Object error) {
    if (!mounted || gen != _generation) return;
    setState(() => _error = 'Đang kết nối lại camera...');
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 2), () {
      if (mounted && gen == _generation) _connect();
    });
  }

  void _close() {
    _retry?.cancel();
    _sub?.cancel();
    _sub = null;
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
