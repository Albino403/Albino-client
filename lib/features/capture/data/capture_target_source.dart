import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';

final class CaptureTargetSource {
  const CaptureTargetSource(this._channel);

  static const _listTargetsMethod = 'capture.listTargets';

  final NativeChannel _channel;

  /// 캡처할 수 있는 모니터와 창을 반환한다. 창은 맨 위에 있는 것부터 온다.
  Future<List<CaptureTarget>> listTargets() async {
    final response = await _channel.invoke<Object?>(_listTargetsMethod);
    try {
      if (response is! List<Object?>) {
        throw const FormatException('Expected a list of capture targets.');
      }
      return [
        for (final item in response)
          if (item is Map<Object?, Object?>)
            CaptureTarget.fromMap(item)
          else
            throw const FormatException('Expected a capture target map.'),
      ];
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
}
