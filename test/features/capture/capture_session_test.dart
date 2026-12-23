import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/capture/data/capture_session.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methodChannel = MethodChannel(NativeChannel.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final session = CaptureSession(NativeChannel());
  final calls = <MethodCall>[];

  void respondWith(Object? response) {
    messenger.setMockMethodCallHandler(methodChannel, (call) async {
      calls.add(call);
      return response;
    });
  }

  Map<String, Object?> rect(int x, int y, int width, int height) => {
    'x': x,
    'y': y,
    'width': width,
    'height': height,
  };

  Map<String, Object?> frame() => {
    'frameId': 7,
    'imageBytes': Uint8List.fromList([1, 2, 3]),
    'frameWidth': 1280,
    'frameHeight': 720,
    'region': rect(10, 20, 300, 40),
    'targetHandle': 42,
    'targetBounds': rect(-100, 50, 1280, 720),
    'dpi': 120,
  };

  setUp(calls.clear);
  tearDown(() => messenger.setMockMethodCallHandler(methodChannel, null));

  test('starts with the selected target and stops', () async {
    respondWith(null);

    await session.start(
      const CaptureTarget(
        kind: CaptureTargetKind.window,
        handle: 42,
        title: 'Game',
        bounds: ScreenRect(x: 0, y: 0, width: 1280, height: 720),
        dpi: 96,
        isPrimary: false,
      ),
    );
    await session.stop();

    expect(calls.map((call) => call.method), ['capture.start', 'capture.stop']);
    expect(calls.first.arguments, {'kind': 'window', 'handle': 42});
  });

  test('reports whether a frame is all black', () async {
    respondWith(frame());
    expect((await session.readFrame())!.black, isFalse);

    respondWith({...frame(), 'black': true});
    expect((await session.readFrame())!.black, isTrue);

    respondWith({...frame(), 'black': 1});
    await expectLater(
      session.readFrame(),
      throwsA(
        isA<NativePlatformException>().having(
          (error) => error.code,
          'code',
          'invalid_native_response',
        ),
      ),
    );
  });

  test('reads a cropped frame with its target geometry', () async {
    respondWith(frame());

    final result = await session.readFrame(
      afterFrameId: 6,
      region: const ScreenRect(x: 10, y: 20, width: 300, height: 40),
    );

    expect(calls.single.arguments, {
      'afterFrameId': 6,
      'region': rect(10, 20, 300, 40),
    });
    expect(result!.frameId, 7);
    expect(result.imageBytes, [1, 2, 3]);
    expect(
      result.region,
      const ScreenRect(x: 10, y: 20, width: 300, height: 40),
    );
    expect(result.targetBounds.x, -100);
    expect(result.dpi, 120);
  });

  test('reads a gray image with and without the frame', () async {
    final gray = {
      'width': 2,
      'height': 1,
      'scale': 3,
      'pixels': Uint8List.fromList([10, 20]),
    };
    respondWith(frame());
    expect((await session.readFrame())!.gray, isNull);
    respondWith({...frame(), 'gray': gray});
    expect((await session.readFrame())!.gray!.scale, 3);

    respondWith({...gray, 'frameId': 8});
    final result = await session.readGray(
      afterFrameId: 7,
      region: const ScreenRect(x: 10, y: 20, width: 300, height: 40),
    );
    expect(calls.last.method, 'capture.readGray');
    expect(calls.last.arguments, {
      'afterFrameId': 7,
      'region': rect(10, 20, 300, 40),
    });
    expect(result!.frameId, 8);
    expect(result.image.pixels, [10, 20]);

    respondWith(null);
    expect(await session.readGray(afterFrameId: 8), isNull);
    respondWith({...gray, 'frameId': 9, 'width': 3});
    await expectLater(
      session.readGray(afterFrameId: 8),
      throwsA(isA<NativePlatformException>()),
    );
  });

  test('returns null when the screen has not changed', () async {
    respondWith(null);
    expect(await session.readFrame(afterFrameId: 7), isNull);
  });

  test('rejects malformed frames', () async {
    respondWith(frame()..remove('imageBytes'));
    await expectLater(
      session.readFrame(),
      throwsA(
        isA<NativePlatformException>().having(
          (error) => error.code,
          'code',
          'invalid_native_response',
        ),
      ),
    );
  });

  test('reports a closed target', () async {
    messenger.setMockMethodCallHandler(methodChannel, (call) async {
      throw PlatformException(code: CaptureErrorCode.targetClosed);
    });
    await expectLater(
      session.readFrame(),
      throwsA(
        isA<NativePlatformException>().having(
          (error) => error.code,
          'code',
          CaptureErrorCode.targetClosed,
        ),
      ),
    );
  });
}
