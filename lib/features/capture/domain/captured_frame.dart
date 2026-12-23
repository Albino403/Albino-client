import 'dart:typed_data';

import 'package:albino_client/features/capture/domain/capture_target.dart';

final class CapturedFrame {
  const CapturedFrame({
    required this.frameId,
    required this.imageBytes,
    required this.frameWidth,
    required this.frameHeight,
    required this.region,
    required this.targetHandle,
    required this.targetBounds,
    required this.dpi,
    this.black = false,
  });

  factory CapturedFrame.fromMap(Map<Object?, Object?> map) {
    return CapturedFrame(
      frameId: readNativeValue<int>(map, 'frameId'),
      imageBytes: readNativeValue<Uint8List>(map, 'imageBytes'),
      frameWidth: readNativeValue<int>(map, 'frameWidth'),
      frameHeight: readNativeValue<int>(map, 'frameHeight'),
      region: ScreenRect.fromMap(
        readNativeValue<Map<Object?, Object?>>(map, 'region'),
      ),
      targetHandle: readNativeValue<int>(map, 'targetHandle'),
      targetBounds: ScreenRect.fromMap(
        readNativeValue<Map<Object?, Object?>>(map, 'targetBounds'),
      ),
      dpi: readNativeValue<int>(map, 'dpi'),
      black: readNativeValue<bool?>(map, 'black') ?? false,
    );
  }

  /// 앱이 실행되는 동안 세션이 바뀌어도 계속 증가한다.
  final int frameId;

  /// [region]만 담은 JPEG 이미지.
  final Uint8List imageBytes;
  final int frameWidth;
  final int frameHeight;

  /// 전체 프레임에서 [imageBytes]가 차지하는 영역.
  final ScreenRect region;
  final int targetHandle;
  final ScreenRect targetBounds;
  final int dpi;

  /// [region]이 모두 검은색인지 여부. 보호된 영상은 이렇게 캡처된다.
  final bool black;
}
