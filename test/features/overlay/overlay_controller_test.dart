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

  test(
    'attaches a HWND and reads physical coordinates including negatives',
    () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'overlay.getStatus') {
          return <String, Object>{
            'state': 'attached',
            'tracking': false,
            'visible': false,
            'x': -1920,
            'y': 40,
            'width': 1200,
            'height': 800,
            'dpi': 144,
          };
        }
        return null;
      });
      final controller = OverlayController(
        channel: NativeChannel(channel: channel),
      );
      addTearDown(controller.dispose);
      await controller.attach(' 0x1234 ');
      expect(calls.first.method, 'overlay.attach');
      expect(calls.first.arguments, '0x1234');
      expect(controller.snapshot?.x, -1920);
      expect(controller.snapshot?.dpi, 144);
    },
  );

  test('rejects malformed overlay status', () {
    expect(
      () => OverlaySnapshot.fromMap({'state': 'visible'}),
      throwsFormatException,
    );
  });

  test('notifies once when the tracked target closes', () async {
    var closed = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'overlay.getStatus') {
        return <String, Object>{
          'state': 'target_closed',
          'tracking': false,
          'visible': false,
          'x': 0,
          'y': 0,
          'width': 0,
          'height': 0,
          'dpi': 96,
        };
      }
      return null;
    });
    final controller = OverlayController(
      channel: NativeChannel(channel: channel),
      onTargetClosed: () async {
        closed++;
      },
    );
    addTearDown(controller.dispose);
    await controller.start();
    await controller.stop();
    expect(closed, 1);
  });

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
