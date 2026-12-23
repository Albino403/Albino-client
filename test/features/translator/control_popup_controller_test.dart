import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/translator/control_popup_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('albino/native');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  Map<String, Object> snapshot(
    int revision,
    String state, {
    bool original = false,
  }) => {
    'revision': revision,
    'state': state,
    'busy': false,
    'original': original,
  };
  Future<void> publish(Object? value) => messenger.handlePlatformMessage(
    channel.name,
    const StandardMethodCodec().encodeMethodCall(
      MethodCall('controlWindow.state', value),
    ),
    null,
  );
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'mirrors main session and ignores stale snapshots without creating overlay',
    () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'controlWindow.snapshot') {
          return snapshot(2, 'running');
        }
        return null;
      });
      final controller = ControlPopupController();
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.state, TranslationState.running);
      await publish(snapshot(4, 'paused', original: true));
      await publish(snapshot(3, 'running'));
      expect(controller.state, TranslationState.paused);
      expect(controller.original, isTrue);
      await controller.command('pauseToggle');
      await controller.command('original');
      await controller.command('stop');
      await controller.command('start');
      expect(calls.map((c) => c.method), [
        'controlWindow.snapshot',
        'controlWindow.command',
        'controlWindow.command',
        'controlWindow.command',
      ]);
      expect(calls.skip(1).map((c) => c.arguments), [
        'pauseToggle',
        'original',
        'stop',
      ]);
    },
  );

  test('rejects malformed data and permits snapshot retry', () async {
    var response = <String, Object>{'state': 'running'};
    messenger.setMockMethodCallHandler(channel, (_) async => response);
    final controller = ControlPopupController();
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.ready, isFalse);
    expect(controller.errorCode, 'invalid_control_state');
    response = snapshot(1, 'paused');
    await controller.load();
    expect(controller.ready, isTrue);
    expect(controller.errorCode, isNull);
  });

  test(
    'command failure preserves mirrored state and releases sending flag',
    () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'controlWindow.snapshot') {
          return snapshot(1, 'running');
        }
        throw PlatformException(code: 'control_window_failed');
      });
      final controller = ControlPopupController();
      addTearDown(controller.dispose);
      await controller.load();
      await controller.command('stop');
      expect(controller.state, TranslationState.running);
      expect(controller.sending, isFalse);
      expect(controller.errorCode, 'control_window_failed');
    },
  );
}
