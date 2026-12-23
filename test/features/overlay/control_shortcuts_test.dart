import 'dart:async';

import 'package:albino_client/features/overlay/control_shortcuts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('albino/native');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('routes native control events through the shared channel', () async {
    final commands = <String>[];
    final shortcuts = ControlShortcuts(
      onCommand: (command) async {
        commands.add(command);
      },
    );
    const codec = StandardMethodCodec();
    await messenger.handlePlatformMessage(
      channel.name,
      codec.encodeMethodCall(const MethodCall('control.command', 'stop')),
      null,
    );
    await messenger.handlePlatformMessage(
      channel.name,
      codec.encodeMethodCall(const MethodCall('control.command', 42)),
      null,
    );
    expect(commands, ['stop']);
    shortcuts.dispose();
  });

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

  test('releases shortcuts when turned off during registration', () async {
    final calls = <String>[];
    final gate = Completer<void>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'hotkey.register') await gate.future;
      return null;
    });
    final shortcuts = ControlShortcuts(onCommand: (_) async {});
    final enabling = shortcuts.setEnabled(true);
    await shortcuts.setEnabled(false);
    gate.complete();
    await enabling;
    expect(calls, ['hotkey.register', 'hotkey.unregister']);
    expect(shortcuts.enabled, isFalse);
    shortcuts.dispose();
  });

  test('a late disposal keeps the next owner connected', () async {
    final commands = <String>[];
    final old = ControlShortcuts(onCommand: (_) async {});
    final next = ControlShortcuts(
      onCommand: (command) async => commands.add(command),
    );
    old.dispose();
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('control.command', 'stop'),
      ),
      null,
    );
    expect(commands, ['stop']);
    next.dispose();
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

  test(
    'keeps registration state on release failure and retries on disposal',
    () async {
      final calls = <String>[];
      var failRelease = true;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'hotkey.unregister' && failRelease) {
          throw PlatformException(code: 'hotkey_unregister_failed');
        }
        return null;
      });
      final shortcuts = ControlShortcuts(onCommand: (_) async {});
      await shortcuts.setEnabled(true);
      await shortcuts.setEnabled(false);
      expect(shortcuts.enabled, isTrue);
      expect(shortcuts.errorCode, 'hotkey_unregister_failed');
      failRelease = false;
      shortcuts.dispose();
      await Future<void>.delayed(Duration.zero);
      expect(calls, [
        'hotkey.register',
        'hotkey.unregister',
        'hotkey.unregister',
      ]);
    },
  );
}
