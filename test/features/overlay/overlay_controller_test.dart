import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/features/overlay/overlay_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('albino/native');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('controls use the shared native channel in lifecycle order', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
    final controller = OverlayController(
      channel: NativeChannel(channel: channel),
    );
    addTearDown(controller.dispose);
    await controller.create();
    await controller.show();
    await controller.hide();
    await controller.close();
    expect(calls, [
      'overlay.create',
      'overlay.show',
      'overlay.hide',
      'overlay.close',
    ]);
    expect(controller.busy, isFalse);
  });

  test('native failure resets busy state and permits retry', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'overlay_create_failed');
    });
    final controller = OverlayController(
      channel: NativeChannel(channel: channel),
    );
    addTearDown(controller.dispose);
    await controller.create();
    expect(controller.status, contains('overlay_create_failed'));
    expect(controller.busy, isFalse);
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    await controller.create();
    expect(controller.status, 'overlay.create 완료');
  });
}
