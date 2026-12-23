import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/core/platform/native_platform_info.dart';
import 'package:flutter/services.dart';

final class NativeChannel {
  NativeChannel({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'albino/native';
  static const _getPlatformInfoMethod = 'platform.getInfo';

  final MethodChannel _channel;

  /// Registers the single receiver for native-to-Dart events on this channel.
  void setEventHandler(Future<void> Function(String, Object?)? handler) {
    _channel.setMethodCallHandler(
      handler == null
          ? null
          : (call) async {
              await handler(call.method, call.arguments);
              return null;
            },
    );
  }

  Future<T?> invoke<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (error, stackTrace) {
      Error.throwWithStackTrace(
        NativePlatformException(
          code: error.code,
          message: error.message ?? 'Native method $method failed.',
          details: error.details,
        ),
        stackTrace,
      );
    } on MissingPluginException catch (error, stackTrace) {
      Error.throwWithStackTrace(
        NativePlatformException(
          code: 'native_channel_unavailable',
          message: 'Native method $method is unavailable.',
          details: error.message,
        ),
        stackTrace,
      );
    }
  }

  Future<NativePlatformInfo> getPlatformInfo() async {
    final response = await invoke<Object?>(_getPlatformInfoMethod);
    if (response is! Map<Object?, Object?>) {
      throw const NativePlatformException(
        code: 'invalid_native_response',
        message: 'platform.getInfo returned an invalid response.',
      );
    }

    try {
      return NativePlatformInfo.fromMap(response);
    } on FormatException catch (error, stackTrace) {
      Error.throwWithStackTrace(
        NativePlatformException(
          code: 'invalid_native_response',
          message: error.message,
          details: response,
        ),
        stackTrace,
      );
    }
  }
}
