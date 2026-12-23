import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/features/broadcast/broadcast_controller.dart';
import 'package:albino_client/features/broadcast/broadcast_status.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/translation/domain/screen_translation.dart';
import 'package:albino_client/features/translation/domain/translation_result.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const channel = MethodChannel(NativeChannel.channelName);
  const window = CaptureTarget(
    kind: CaptureTargetKind.window,
    handle: 7,
    title: '게임',
    bounds: ScreenRect(x: 100, y: 50, width: 800, height: 600),
    dpi: 96,
    isPrimary: false,
  );
  const monitor = CaptureTarget(
    kind: CaptureTargetKind.monitor,
    handle: 9,
    title: r'\\.\DISPLAY1',
    bounds: ScreenRect(x: 0, y: 0, width: 1920, height: 1080),
    dpi: 96,
    isPrimary: true,
  );

  late List<MethodCall> calls;
  late Map<String, Object?> status;
  String? startError;

  Map<String, Object?> state(String state, {String? error}) => {
    'state': state,
    'error': ?error,
    'fps': 30.0,
    'bitrateKbps': 6000.0,
    'droppedFrames': 2,
    'reconnects': 1,
    'sound': true,
    'microphone': false,
    'minimized': false,
  };

  setUp(() {
    calls = [];
    status = state('connecting');
    startError = null;
  });

  BroadcastController create(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'stream.start' && startError != null) {
        throw PlatformException(code: startError!);
      }
      return call.method == 'stream.status' ? status : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    return BroadcastController();
  }

  BroadcastSettings settings({
    CaptureTarget target = window,
    bool captions = true,
  }) => BroadcastSettings(
    target: target,
    platform: BroadcastPlatform.youtube,
    address: 'rtmp://example.test/live2',
    quality: BroadcastQuality.p1080f30,
    captions: captions,
    microphone: false,
  );

  TranslationResult translation({
    int handle = 7,
    ScreenRect bounds = const ScreenRect(
      x: 100,
      y: 50,
      width: 800,
      height: 600,
    ),
    List<TranslatedItem>? items,
  }) => TranslationResult(
    frameId: 1,
    items:
        items ??
        const [
          TranslatedItem(
            text: 'Shop',
            translatedText: '상점',
            box: TextBox(x: 10, y: 20, width: 30, height: 40),
            confidence: 1,
          ),
        ],
    captureInfo: CaptureInfo(
      targetHandle: handle,
      frameWidth: 800,
      frameHeight: 600,
      targetBounds: bounds,
      dpi: 96,
    ),
  );

  int count(String method) =>
      calls.where((call) => call.method == method).length;
  Map<Object?, Object?> lastCaptions() =>
      calls.lastWhere((call) => call.method == 'stream.setCaptions').arguments
          as Map<Object?, Object?>;
  const poll = Duration(milliseconds: 500);

  testWidgets('starts with the settings and follows the native state', (
    tester,
  ) async {
    final controller = create(tester);
    await controller.start(settings(), key: 'secret');
    expect(calls.first.method, 'stream.start');
    expect(calls.first.arguments, {
      'kind': 'window',
      'handle': 7,
      'width': 1920,
      'height': 1080,
      'fps': 30,
      'bitrateKbps': 6000,
      'microphone': false,
      'address': 'rtmp://example.test/live2',
      'key': 'secret',
    });
    expect(controller.phase, BroadcastPhase.connecting);

    status = state('live');
    await tester.pump(poll);
    expect(controller.phase, BroadcastPhase.live);
    expect(controller.stats.bitrateKbps, 6000);
    expect(controller.stats.droppedFrames, 2);

    status = state('reconnecting');
    await tester.pump(poll);
    expect(controller.phase, BroadcastPhase.reconnecting);
    expect(controller.isActive, isTrue);

    await controller.stop();
    expect(controller.phase, isNull);
    expect(count('stream.stop'), 1);
    final polls = count('stream.status');
    await tester.pump(poll * 4);
    expect(count('stream.status'), polls);
    controller.dispose();
  });

  testWidgets('a second start is ignored while a broadcast runs', (
    tester,
  ) async {
    final controller = create(tester);
    await controller.start(settings(), key: 'a');
    await controller.start(settings(), key: 'b');
    expect(count('stream.start'), 1);
    controller.dispose();
    await tester.pump();
    expect(count('stream.stop'), 1);
  });

  for (final (code, phase) in [
    ('stream_rejected', BroadcastPhase.invalidKey),
    ('stream_network_lost', BroadcastPhase.networkLost),
    ('stream_connect_failed', BroadcastPhase.unreachable),
    ('stream_no_encoder', BroadcastPhase.noEncoder),
    ('capture_target_closed', BroadcastPhase.targetClosed),
    ('capture_target_protected', BroadcastPhase.targetProtected),
    ('stream_encoder_failed', BroadcastPhase.failed),
  ]) {
    testWidgets('$code ends the broadcast as ${phase.name}', (tester) async {
      final controller = create(tester);
      await controller.start(settings(), key: 'secret');
      status = state('failed', error: code);
      await tester.pump(poll);
      expect(controller.phase, phase);
      expect(phase.isFailure, isTrue);
      expect(controller.isActive, isFalse);
      expect(count('stream.stop'), 1);
      controller.dispose();
    });
  }

  testWidgets('a refused start and an invalid status are failures', (
    tester,
  ) async {
    final controller = create(tester);
    startError = 'capture_target_closed';
    await controller.start(settings(), key: 'secret');
    expect(controller.phase, BroadcastPhase.targetClosed);

    startError = null;
    status = {'state': 'live'};
    await controller.start(settings(), key: 'secret');
    await tester.pump(poll);
    expect(controller.phase, BroadcastPhase.failed);
    controller.dispose();
  });

  testWidgets('sends translations of the broadcast window only', (
    tester,
  ) async {
    final controller = create(tester);
    controller.showTranslation(translation());
    expect(calls, isEmpty);

    await controller.start(settings(), key: 'secret');
    await tester.pump();
    expect(lastCaptions(), {
      'frameWidth': 800,
      'frameHeight': 600,
      'items': [
        {'text': '상점', 'x': 10, 'y': 20, 'width': 30, 'height': 40},
      ],
    });
    expect(controller.showsCaptions, isTrue);

    controller.showTranslation(translation(handle: 8));
    await tester.pump();
    expect(lastCaptions()['items'], isEmpty);
    expect(controller.showsCaptions, isFalse);

    final sent = count('stream.setCaptions');
    final shown = translation();
    controller.showTranslation(shown);
    // The same sentences on a frame that changed elsewhere.
    controller.showTranslation(translation(items: shown.items));
    await tester.pump();
    expect(count('stream.setCaptions'), sent + 1);

    controller.showTranslation(null);
    await tester.pump();
    expect(lastCaptions()['items'], isEmpty);
    controller.dispose();
  });

  testWidgets('places a translated window inside a broadcast monitor', (
    tester,
  ) async {
    final controller = create(tester);
    controller.showTranslation(translation());
    await controller.start(settings(target: monitor), key: 'secret');
    await tester.pump();
    expect(lastCaptions(), {
      'frameWidth': 1920,
      'frameHeight': 1080,
      'items': [
        {'text': '상점', 'x': 110, 'y': 70, 'width': 30, 'height': 40},
      ],
    });

    // A window on another monitor.
    controller.showTranslation(
      translation(
        bounds: const ScreenRect(x: 1920, y: 0, width: 800, height: 600),
      ),
    );
    await tester.pump();
    expect(lastCaptions()['items'], isEmpty);
    controller.dispose();
  });

  testWidgets('captions that are off are never sent', (tester) async {
    final controller = create(tester);
    controller.showTranslation(translation());
    await controller.start(settings(captions: false), key: 'secret');
    controller.showTranslation(translation());
    await tester.pump();
    expect(count('stream.setCaptions'), 0);
    controller.dispose();
  });
}
