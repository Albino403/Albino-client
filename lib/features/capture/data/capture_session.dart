import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/capture/domain/captured_frame.dart';
import 'package:albino_client/features/capture/domain/gray_image.dart';

abstract final class CaptureErrorCode {
  /// macOS에서 화면 녹화 권한이 없다.
  static const accessDenied = 'capture_access_denied';
  static const targetClosed = 'capture_target_closed';
  static const targetProtected = 'capture_target_protected';
  static const unsupported = 'capture_unsupported';
  static const regionOutside = 'capture_region_outside';
  static const exclusionFailed = 'capture_exclusion_failed';
}

/// 네이티브 캡처 세션. 동시에 하나만 열리며, 새로 시작하면 이전 세션은 끝난다.
final class CaptureSession {
  const CaptureSession(this._channel);

  static const _startMethod = 'capture.start';
  static const _readFrameMethod = 'capture.readFrame';
  static const _readGrayMethod = 'capture.readGray';
  static const _stopMethod = 'capture.stop';

  final NativeChannel _channel;

  Future<void> start(CaptureTarget target) {
    return _channel.invoke<void>(_startMethod, {
      'kind': target.kind.name,
      'handle': target.handle,
    });
  }

  /// [afterFrameId]보다 새로운 프레임이 없으면 null을 반환한다.
  ///
  /// [region]은 전체 프레임 기준 픽셀이며, 생략하면 프레임 전체를 읽는다.
  Future<CapturedFrame?> readFrame({
    int afterFrameId = 0,
    ScreenRect? region,
  }) async {
    return _read(_readFrameMethod, afterFrameId, region, CapturedFrame.fromMap);
  }

  /// [readFrame]과 같은 영역의 축소 이미지만 빠르게 읽는다.
  ///
  /// 새 프레임이 없거나 읽을 수 없으면 null을 반환한다. 대상이 닫히는 등의
  /// 오류는 [readFrame]이 알린다.
  Future<GrayFrame?> readGray({
    required int afterFrameId,
    ScreenRect? region,
  }) => _read(
    _readGrayMethod,
    afterFrameId,
    region,
    (map) => (
      frameId: readNativeValue<int>(map, 'frameId'),
      image: GrayImage.fromMap(map),
    ),
  );

  Future<T?> _read<T>(
    String method,
    int afterFrameId,
    ScreenRect? region,
    T Function(Map<Object?, Object?> map) fromMap,
  ) async {
    final response = await _channel.invoke<Object?>(method, {
      'afterFrameId': afterFrameId,
      if (region != null)
        'region': {
          'x': region.x,
          'y': region.y,
          'width': region.width,
          'height': region.height,
        },
    });
    if (response == null) {
      return null;
    }
    try {
      if (response is! Map<Object?, Object?>) {
        throw const FormatException('Expected a captured frame map.');
      }
      return fromMap(response);
    } on FormatException catch (error, stackTrace) {
      Error.throwWithStackTrace(
        NativePlatformException(
          code: 'invalid_native_response',
          message: error.message,
        ),
        stackTrace,
      );
    }
  }

  Future<void> stop() => _channel.invoke<void>(_stopMethod);
}
