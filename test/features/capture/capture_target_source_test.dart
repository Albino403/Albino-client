import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/capture/data/capture_target_source.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methodChannel = MethodChannel(NativeChannel.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final source = CaptureTargetSource(NativeChannel());

  void respondWith(Object? response) {
    messenger.setMockMethodCallHandler(methodChannel, (call) async {
      expect(call.method, 'capture.listTargets');
      return response;
    });
  }

  Map<String, Object?> target({
    Object? kind = 'window',
    Object? handle = 0x1F0A2C,
    int width = 1280,
  }) => {
    'kind': kind,
    'handle': handle,
    'title': 'Game',
    'x': -1920,
    'y': 40,
    'width': width,
    'height': 720,
    'dpi': 144,
    'isPrimary': false,
  };

  Matcher throwsInvalidResponse() => throwsA(
    isA<NativePlatformException>().having(
      (error) => error.code,
      'code',
      'invalid_native_response',
    ),
  );

  tearDown(() => messenger.setMockMethodCallHandler(methodChannel, null));

  test('decodes targets including negative screen coordinates', () async {
    respondWith([target(kind: 'monitor'), target()]);

    final targets = await source.listTargets();

    expect(targets.map((item) => item.kind), [
      CaptureTargetKind.monitor,
      CaptureTargetKind.window,
    ]);
    expect(targets.last.handle, 0x1F0A2C);
    expect(targets.last.title, 'Game');
    expect(
      targets.last.bounds,
      const ScreenRect(x: -1920, y: 40, width: 1280, height: 720),
    );
    expect(targets.last.dpi, 144);
  });

  test('rejects a response that is not a list', () async {
    respondWith('unexpected');
    await expectLater(source.listTargets(), throwsInvalidResponse());
  });

  test('rejects malformed targets', () async {
    for (final malformed in [
      target(kind: 'region'),
      target(handle: 'handle'),
      target(width: 0),
    ]) {
      respondWith([malformed]);
      await expectLater(source.listTargets(), throwsInvalidResponse());
    }
  });
}
