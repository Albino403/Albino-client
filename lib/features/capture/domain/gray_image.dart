import 'dart:typed_data';

import 'package:albino_client/features/capture/domain/capture_target.dart';

/// 글자의 움직임을 비교하는 데만 쓰는 축소한 흑백 이미지.
///
/// 화면 내용이 담겨 있어 메모리에만 두고 서버로 보내지 않는다.
final class GrayImage {
  GrayImage({
    required this.width,
    required this.height,
    required this.scale,
    required this.pixels,
  }) {
    if (width <= 0 ||
        height <= 0 ||
        scale <= 0 ||
        pixels.length != width * height) {
      throw const FormatException('Invalid gray image.');
    }
  }

  factory GrayImage.fromMap(Map<Object?, Object?> map) => GrayImage(
    width: readNativeValue<int>(map, 'width'),
    height: readNativeValue<int>(map, 'height'),
    scale: readNativeValue<int>(map, 'scale'),
    pixels: readNativeValue<Uint8List>(map, 'pixels'),
  );

  final int width;
  final int height;

  /// 이 이미지의 한 픽셀이 나타내는 원래 픽셀 수(가로와 세로 각각).
  final int scale;

  /// 위쪽 줄부터 한 픽셀에 1바이트.
  final Uint8List pixels;
}
