import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:syna/features/camera_ai/presentation/mjpeg_view.dart';

List<int> _jpeg(int fill) => [0xFF, 0xD8, fill, fill, fill, 0xFF, 0xD9];

List<int> _part(List<int> jpeg) => [
  ...utf8.encode(
    '--frame\r\nContent-Type: image/jpeg\r\nContent-Length: ${jpeg.length}\r\n\r\n',
  ),
  ...jpeg,
  ...utf8.encode('\r\n'),
];

void main() {
  test('tách các ảnh JPEG trong luồng multipart', () {
    final parser = MjpegFrameParser();
    final frames = parser.add([..._part(_jpeg(1)), ..._part(_jpeg(2))]);
    expect(frames.length, 2);
    expect(frames[0], _jpeg(1));
    expect(frames[1], _jpeg(2));
  });

  test('ảnh bị cắt giữa hai gói dữ liệu được ghép lại', () {
    final parser = MjpegFrameParser();
    final data = _part(_jpeg(7));
    final imageStart = data.indexOf(0xFF);
    expect(parser.add(data.sublist(0, imageStart + 1)), isEmpty);
    expect(parser.add(data.sublist(imageStart + 1, imageStart + 3)), isEmpty);
    expect(parser.add(data.sublist(imageStart + 3)).single, _jpeg(7));
  });

  test('đọc kích thước khung hình từ JPEG thật', () {
    // JPEG 848x480 tối giản: SOI, APP0 (độ dài 4), SOF0.
    final jpeg = Uint8List.fromList([
      0xFF, 0xD8, //
      0xFF, 0xE0, 0x00, 0x04, 0x00, 0x00, //
      0xFF, 0xC0, 0x00, 0x11, 0x08, 0x01, 0xE0, 0x03, 0x50, 0x03, 0x01,
    ]);
    expect(MjpegFrameParser.jpegSize(jpeg), const Size(848, 480));
    expect(MjpegFrameParser.jpegSize(Uint8List.fromList([0xFF, 0xD8])), isNull);
  });
}
