import 'package:albino_client/features/overlay/overlay_frame_sender.dart';
import 'package:albino_client/features/overlay/translation_frame.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('albino/native');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('sends the frame contract and propagates native rejection', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'overlay.setFrame' ? false : null;
    });
    final sender = OverlayFrameSender();
    expect(await sender.send(mockTranslationFrame(7)), isFalse);
    await sender.clear();
    final arguments = calls.first.arguments as Map<Object?, Object?>;
    expect(arguments['frameId'], 7);
    expect(arguments['items'], hasLength(2));
    expect(calls.last.method, 'overlay.clearFrame');
  });
}
