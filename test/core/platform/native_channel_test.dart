import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methodChannel = MethodChannel(NativeChannel.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() async {
    messenger.setMockMethodCallHandler(methodChannel, null);
  });

  test('decodes platform information from Windows', () async {
    messenger.setMockMethodCallHandler(methodChannel, (call) async {
      expect(call.method, 'platform.getInfo');
      expect(call.arguments, isNull);
      return <String, Object?>{
        'operatingSystem': 'windows',
        'nativeApiVersion': 1,
        'processId': 403,
        'is64BitProcess': true,
      };
    });

    final info = await NativeChannel().getPlatformInfo();

    expect(info.operatingSystem, 'windows');
    expect(info.nativeApiVersion, 1);
    expect(info.processId, 403);
    expect(info.is64BitProcess, isTrue);
  });

  test('converts platform errors into a shared native exception', () async {
    messenger.setMockMethodCallHandler(methodChannel, (call) async {
      throw PlatformException(
        code: 'invalid_arguments',
        message: 'Invalid native arguments.',
        details: <String, Object?>{'method': call.method},
      );
    });

    expect(
      NativeChannel().getPlatformInfo,
      throwsA(
        isA<NativePlatformException>()
            .having((error) => error.code, 'code', 'invalid_arguments')
            .having(
              (error) => error.message,
              'message',
              'Invalid native arguments.',
            ),
      ),
    );
  });

  test('rejects malformed native responses', () async {
    messenger.setMockMethodCallHandler(
      methodChannel,
      (call) async => <String, Object?>{'operatingSystem': 'windows'},
    );

    expect(
      NativeChannel().getPlatformInfo,
      throwsA(
        isA<NativePlatformException>().having(
          (error) => error.code,
          'code',
          'invalid_native_response',
        ),
      ),
    );
  });

  test('reports an unavailable native channel', () async {
    expect(
      NativeChannel().getPlatformInfo,
      throwsA(
        isA<NativePlatformException>().having(
          (error) => error.code,
          'code',
          'native_channel_unavailable',
        ),
      ),
    );
  });
}
