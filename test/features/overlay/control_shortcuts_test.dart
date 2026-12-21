import 'package:albino_client/features/overlay/control_shortcuts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('albino/native');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('registers configurable shortcuts and releases them', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    final shortcuts = ControlShortcuts(onCommand: (_) async {});
    await shortcuts.setEnabled(true);
    expect(shortcuts.enabled, isTrue);
    expect(calls.first.method, 'hotkey.register');
    expect(calls.first.arguments, hasLength(4));
    await shortcuts.setEnabled(false);
    expect(calls.last.method, 'hotkey.unregister');
    shortcuts.dispose();
  });

  test('reports registration conflicts without claiming enabled', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'hotkey_registration_failed');
    });
    final shortcuts = ControlShortcuts(onCommand: (_) async {});
    await shortcuts.setEnabled(true);
    expect(shortcuts.enabled, isFalse);
    expect(shortcuts.errorCode, 'hotkey_registration_failed');
    shortcuts.dispose();
  });
}
