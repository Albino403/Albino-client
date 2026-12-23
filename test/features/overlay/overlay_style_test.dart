import 'dart:async';

import 'package:albino_client/features/overlay/overlay_style.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('albino/native');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('loads the applied style and sends changes', () async {
    final sent = <Object?>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'overlay.getStyle') {
        return {'textScale': 1.4, 'highContrast': true};
      }
      sent.add(call.arguments);
      return null;
    });
    final controller = OverlayStyleController();
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.textSize, OverlayTextSize.large);
    expect(controller.highContrast, isTrue);

    await controller.update(textSize: OverlayTextSize.extraLarge);
    await controller.update(highContrast: false);
    expect(sent, [
      {'textScale': 1.8, 'highContrast': true},
      {'textScale': 1.8, 'highContrast': false},
    ]);
    expect(controller.errorCode, isNull);
  });

  test('a choice made while loading is kept', () async {
    final loading = Completer<Object?>();
    messenger.setMockMethodCallHandler(
      channel,
      (call) =>
          call.method == 'overlay.getStyle' ? loading.future : Future.value(),
    );
    final controller = OverlayStyleController();
    addTearDown(controller.dispose);
    final load = controller.load();
    await controller.update(textSize: OverlayTextSize.large);
    loading.complete({'textScale': 1.0, 'highContrast': true});
    await load;
    expect(controller.textSize, OverlayTextSize.large);
    expect(controller.highContrast, isFalse);
  });

  test('reports a rejected change and clears it after a retry', () async {
    var fail = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (fail) throw PlatformException(code: 'invalid_style');
      return null;
    });
    final controller = OverlayStyleController();
    addTearDown(controller.dispose);
    await controller.update(highContrast: true);
    expect(controller.errorCode, 'invalid_style');
    fail = false;
    await controller.update(highContrast: true);
    expect(controller.errorCode, isNull);
  });
}
