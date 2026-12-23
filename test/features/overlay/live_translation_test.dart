import 'dart:async';

import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/features/capture/data/capture_session.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/overlay/live_translation.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/speech/speech_reader.dart';
import 'package:albino_client/features/translation/domain/screen_translation.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:albino_client/features/translation/presentation/translation_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

CaptureTarget _target({
  int handle = 42,
  CaptureTargetKind kind = CaptureTargetKind.window,
}) => CaptureTarget(
  kind: kind,
  handle: handle,
  title: 'Game',
  bounds: const ScreenRect(x: 0, y: 0, width: 1280, height: 720),
  dpi: 96,
  isPrimary: false,
);

/// Native side with one captured screen. A changed screen gets a new frame ID.
class _FakeNative {
  final calls = <MethodCall>[];
  final errors = <String, String>{};
  Completer<void>? holdFrame;
  int frameId = 1;
  int image = 1;

  /// How far the text has scrolled down, or null for a screen without a gray
  /// image.
  int? scrolled;

  /// A bright pattern where the server finds the text.
  Map<String, Object> gray() {
    const width = 320, height = 180;
    final pixels = Uint8List(width * height);
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 70; x++) {
        final row = 6 + scrolled! + y;
        if (row >= 0 && row < height) {
          pixels[row * width + 5 + x] = (x * 37 + y * 91) % 251;
        }
      }
    }
    return {'width': width, 'height': height, 'scale': 1, 'pixels': pixels};
  }

  /// Top of the only item in every frame sent to the overlay, or null when it
  /// was hidden.
  List<Object?> get tops => [
    for (final call in calls)
      if (call.method == 'overlay.setFrame')
        switch ((call.arguments as Map)['items']) {
          [{'bbox': {'y': final Object y}}, ...] => y,
          _ => null,
        },
  ];

  List<String> get methods => [for (final call in calls) call.method];

  /// Translated texts of every frame sent to the overlay.
  List<List<Object?>> get shown => [
    for (final call in calls)
      if (call.method == 'overlay.setFrame')
        [
          for (final item in (call.arguments as Map)['items'] as List)
            (item as Map)['translatedText'],
        ],
  ];

  void show(int newImage) {
    image = newImage;
    frameId++;
  }

  Future<Object?> handle(MethodCall call) async {
    calls.add(call);
    if (errors[call.method] case final code?) {
      throw PlatformException(code: code);
    }
    switch (call.method) {
      case 'overlay.setFrame':
        await holdFrame?.future;
        return true;
      case 'capture.readGray':
        final arguments = call.arguments as Map;
        if (frameId <= (arguments['afterFrameId'] as int)) return null;
        return {...gray(), 'frameId': frameId};
      case 'capture.readFrame':
        final arguments = call.arguments as Map;
        if (frameId <= (arguments['afterFrameId'] as int)) return null;
        const full = {'x': 0, 'y': 0, 'width': 1280, 'height': 720};
        return {
          'frameId': frameId,
          'imageBytes': Uint8List.fromList([image]),
          'frameWidth': 1280,
          'frameHeight': 720,
          'region': arguments['region'] ?? full,
          'targetHandle': 42,
          'targetBounds': full,
          'dpi': 96,
          if (scrolled != null) 'gray': gray(),
        };
    }
    return null;
  }
}

class _FakeServer {
  Completer<void>? hold;
  ApiException? error;
  int requests = 0;

  TextTilt? tilt;

  /// Texts per request; null is a sentence that could not be translated.
  List<String?> Function(int image) answer = (image) => ['번역 $image'];

  Future<ScreenTranslation> translate({
    required String frameId,
    required String sessionId,
    required Uint8List jpegBytes,
    required TranslationOptions options,
  }) async {
    requests++;
    await hold?.future;
    if (error case final error?) throw error;
    return ScreenTranslation(
      frameId: frameId,
      skipped: false,
      blocks: [
        for (final text in answer(jpegBytes.single))
          RecognizedText(
            text: 'text',
            translatedText: text,
            confidence: 0.9,
            box: const TextBox(x: 5, y: 6, width: 70, height: 8),
            cached: false,
            language: 'en',
            failed: text == null,
            tilt: tilt,
          ),
      ],
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const tick = Duration(milliseconds: 700);
  const channel = MethodChannel(NativeChannel.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late _FakeNative native;
  late _FakeServer server;
  late TranslationSession session;
  late TranslationController translation;
  late LiveTranslation live;
  late SpeechReader speech;

  void testLive(String name, Future<void> Function(WidgetTester) body) {
    testWidgets(name, (tester) async {
      native = _FakeNative();
      server = _FakeServer();
      messenger.setMockMethodCallHandler(channel, native.handle);
      final capture = CaptureSession(NativeChannel());
      session = TranslationSession();
      translation = TranslationController(
        readFrame: capture.readFrame,
        translate: server.translate,
        deleteSession: (_) async {},
      );
      live = LiveTranslation(
        session: session,
        translation: translation,
        capture: capture,
        speech: speech = SpeechReader(),
      );
      await body(tester);
      live.dispose();
      translation.dispose();
      session.dispose();
      speech.dispose();
      await tester.pump(tick);
      messenger.setMockMethodCallHandler(channel, null);
    });
  }

  Future<void> start(WidgetTester tester, {ScreenRect? region}) async {
    unawaited(live.start(_target(), region: region));
    await tester.pump();
    await tester.pump();
  }

  testLive('sends the slanted box in coordinates of the whole window', (
    tester,
  ) async {
    server.tilt = const TextTilt(
      angle: -15,
      centerX: 40,
      centerY: 10,
      width: 72,
      height: 8,
    );
    await start(
      tester,
      region: const ScreenRect(x: 100, y: 200, width: 300, height: 100),
    );
    final frame =
        native.calls.firstWhere((c) => c.method == 'overlay.setFrame').arguments
            as Map;
    expect(((frame['items'] as List).single as Map)['tilt'], {
      'angle': -15.0,
      'centerX': 140.0,
      'centerY': 210.0,
      'width': 72.0,
      'height': 8.0,
    });
  });

  testLive('shows results over the chosen window until stopped', (
    tester,
  ) async {
    await start(
      tester,
      region: const ScreenRect(x: 100, y: 200, width: 300, height: 100),
    );
    expect(session.state, TranslationState.running);
    expect(
      native.methods.where(
        (method) => const {
          'capture.start',
          'overlay.attach',
          'overlay.start',
          'overlay.show',
          'overlay.setFrame',
        }.contains(method),
      ),
      [
        'capture.start',
        'overlay.attach',
        'overlay.start',
        'overlay.show',
        'overlay.setFrame',
      ],
    );
    expect(
      native.calls.firstWhere((c) => c.method == 'overlay.attach').arguments,
      '42',
    );
    final frame =
        native.calls.firstWhere((c) => c.method == 'overlay.setFrame').arguments
            as Map;
    expect(frame['captureInfo'], {'width': 1280, 'height': 720});
    // The region origin is added once.
    expect(((frame['items'] as List).single as Map)['bbox'], {
      'x': 105.0,
      'y': 206.0,
      'width': 70.0,
      'height': 8.0,
    });

    await session.stop();
    await tester.pump(tick);
    expect(translation.status, TranslationStatus.idle);
    expect(native.methods, contains('overlay.clearFrame'));
    expect(native.methods.sublist(native.methods.length - 2), [
      'capture.stop',
      'overlay.detach',
    ]);
  });

  testLive('pause and resume drive the translator', (tester) async {
    await start(tester);
    await session.pause();
    expect(translation.status, TranslationStatus.paused);
    native.show(2);
    await tester.pump(tick);
    expect(native.shown, [
      ['번역 1'],
    ]);
    await session.resume();
    await tester.pump();
    expect(translation.status, TranslationStatus.running);
    expect(native.shown.last, ['번역 2']);
  });

  testLive('reads translations aloud until paused or stopped', (tester) async {
    Iterable<Object?> spoken() => native.calls
        .where((c) => c.method == 'speech.speak')
        .map((c) => (c.arguments as Map)['text']);
    await start(tester);
    expect(spoken(), isEmpty);
    speech.start();
    await tester.pump();
    expect(spoken(), ['번역 1']);
    expect(speech.phase, SpeechPhase.speaking);

    await session.pause();
    expect(native.methods, contains('speech.stop'));
    expect(speech.phase, SpeechPhase.waiting);
    native.show(2);
    await session.resume();
    await tester.pump();
    expect(spoken(), ['번역 1', '번역 2']);

    await session.stop();
    expect(speech.phase, SpeechPhase.waiting);
    expect(speech.current, isNull);
  });

  testLive('leaves out untranslated text and clears an empty screen', (
    tester,
  ) async {
    server.answer = (image) => image == 1 ? ['번역', null] : [];
    await start(tester);
    expect(native.shown.last, ['번역']);
    native.show(2);
    await tester.pump(tick);
    expect(native.shown.last, isEmpty);
  });

  testLive('shows a retried translation of a still screen', (tester) async {
    server.answer = (_) => [server.requests == 1 ? null : '번역'];
    await start(tester);
    expect(native.shown, [isEmpty]);
    for (var i = 0; i < 4; i++) {
      await tester.pump(tick);
    }
    expect(native.shown.last, ['번역']);
  });

  testLive('keeps the latest result while the overlay is busy', (tester) async {
    final hold = native.holdFrame = Completer<void>();
    await start(tester);
    for (final image in [2, 3]) {
      native.show(image);
      await tester.pump(tick);
    }
    expect(native.shown, [
      ['번역 1'],
    ]);
    native.holdFrame = null;
    hold.complete();
    await tester.pump();
    expect(native.shown, [
      ['번역 1'],
      ['번역 3'],
    ]);
  });

  testLive('drops a late answer of the previous session', (tester) async {
    final hold = server.hold = Completer<void>();
    await start(tester);
    await session.stop();
    server.hold = null;
    native.show(2);
    await start(tester);
    hold.complete();
    await tester.pump(tick);
    expect(native.shown, [
      ['번역 2'],
    ]);
  });

  testLive('a restart right after a stop keeps its own target', (tester) async {
    await start(tester);
    native.calls.clear();
    unawaited(session.stop());
    unawaited(live.start(_target(handle: 7)));
    await tester.pump();
    await tester.pump();
    expect(session.state, TranslationState.running);
    expect(
      native.methods.lastIndexOf('overlay.detach'),
      lessThan(native.methods.indexOf('overlay.attach')),
    );
    expect(
      native.methods.lastIndexOf('capture.stop'),
      lessThan(native.methods.indexOf('capture.start')),
    );
  });

  testLive('reports a closed window and releases it', (tester) async {
    await start(tester);
    native.errors['capture.readFrame'] = 'capture_target_closed';
    await tester.pump(tick);
    await tester.pump();
    expect(session.state, TranslationState.error);
    expect(session.errorCode, 'capture_target_closed');
    expect(translation.status, TranslationStatus.idle);
    expect(native.methods, containsAll(['capture.stop', 'overlay.detach']));

    native.errors.clear();
    await start(tester);
    expect(session.state, TranslationState.running);
    expect(session.errorCode, isNull);
  });

  testLive('reports a server failure', (tester) async {
    server.error = const ApiException(
      code: ApiErrorCode.notConfigured,
      message: 'missing',
    );
    await start(tester);
    expect(session.state, TranslationState.error);
    expect(session.errorCode, ApiErrorCode.notConfigured);
    expect(native.shown, isEmpty);
  });

  for (final method in ['capture.start', 'overlay.attach', 'overlay.show']) {
    testLive('a failed $method releases the window', (tester) async {
      native.errors[method] = 'failed';
      await start(tester);
      expect(session.state, TranslationState.error);
      expect(session.errorCode, 'failed');
      expect(translation.status, TranslationStatus.idle);
      expect(native.methods, containsAll(['capture.stop', 'overlay.detach']));
      expect(native.methods, isNot(contains('capture.readFrame')));
    });
  }

  testLive('follows scrolled text until the next translation', (tester) async {
    const track = Duration(milliseconds: 120);
    native.scrolled = 0;
    await start(tester);
    expect(native.tops, [6]);
    final requests = server.requests;

    server.hold = Completer<void>();
    native
      ..scrolled = 40
      ..frameId += 1;
    await tester.pump(track);
    await tester.pump();
    expect(native.tops, [6, 46]);
    // A still screen is not sent to the overlay again.
    await tester.pump(track);
    expect(native.tops, [6, 46]);
    expect(server.requests, requests);

    await session.pause();
    native
      ..scrolled = 60
      ..frameId += 1;
    await tester.pump(track);
    expect(native.tops, [6, 46]);
    server.hold!.complete();
    server.hold = null;
  });

  testLive('moves the slanted box along with its text', (tester) async {
    server.tilt = const TextTilt(
      angle: -15,
      centerX: 40,
      centerY: 10,
      width: 72,
      height: 8,
    );
    native.scrolled = 0;
    await start(tester);
    native
      ..scrolled = 40
      ..frameId += 1;
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pump();
    final frame =
        native.calls.lastWhere((c) => c.method == 'overlay.setFrame').arguments
            as Map;
    expect(
      ((frame['items'] as List).single as Map)['tilt'],
      allOf(containsPair('centerX', 40.0), containsPair('centerY', 50.0)),
    );
  });

  testLive('shows a late translation where its text is now', (tester) async {
    final hold = server.hold = Completer<void>();
    native.scrolled = 0;
    await start(tester);
    expect(native.tops, isEmpty);
    native
      ..scrolled = 30
      ..frameId += 1;
    hold.complete();
    server.hold = null;
    await tester.pump();
    await tester.pump();
    expect(native.tops, [36]);
  });

  testLive('shows the translation when text cannot be followed', (
    tester,
  ) async {
    native.scrolled = 0;
    native.errors['capture.readGray'] = 'failed';
    await start(tester);
    native.frameId++;
    await tester.pump(const Duration(milliseconds: 360));
    expect(native.tops, [6]);
    expect(session.state, TranslationState.running);
  });

  testLive('shows results over a whole monitor', (tester) async {
    unawaited(live.start(_target(kind: CaptureTargetKind.monitor)));
    await tester.pump();
    await tester.pump();
    expect(session.state, TranslationState.running);
    expect(
      native.calls.firstWhere((c) => c.method == 'capture.start').arguments,
      containsPair('kind', 'monitor'),
    );
    expect(
      native.calls
          .firstWhere((c) => c.method == 'overlay.attachMonitor')
          .arguments,
      42,
    );
    expect(native.methods, isNot(contains('overlay.attach')));
    expect(native.shown, [
      ['번역 1'],
    ]);
  });

  testLive('a disconnected monitor releases the capture', (tester) async {
    native.errors['overlay.attachMonitor'] = 'invalid_target';
    await live.start(_target(kind: CaptureTargetKind.monitor));
    expect(session.errorCode, 'invalid_target');
    expect(native.methods, containsAll(['capture.stop', 'overlay.detach']));
  });

  testLive('sends no more items than the overlay accepts', (tester) async {
    server.answer = (_) => List.filled(300, '번역');
    await start(tester);
    expect(native.shown.single, hasLength(256));
  });
}
