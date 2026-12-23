import 'dart:async';

import 'package:albino_client/features/overlay/translation_frame.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('albino/native');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('stop waits for an in-flight frame instead of being dropped', () async {
    final started = Completer<void>();
    final finish = Completer<void>();
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'overlay.setFrame') {
        started.complete();
        await finish.future;
        return true;
      }
      return null;
    });
    final session = TranslationSession();
    addTearDown(session.dispose);
    await session.start(useMock: false);
    final frame = session.acceptFrame(mockTranslationFrame(1));
    await started.future;
    final stop = session.stop();
    finish.complete();
    await Future.wait([frame, stop]);
    expect(session.state, TranslationState.stopped);
    expect(calls.sublist(calls.length - 2), [
      'overlay.hide',
      'overlay.clearFrame',
    ]);
  });

  test('a native failure requests upstream stop', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'overlay.setFrame') {
        throw PlatformException(code: 'invalid_frame');
      }
      return null;
    });
    final session = TranslationSession();
    final commands = <TranslationCommand>[];
    final subscription = session.commands.listen(commands.add);
    await session.start(useMock: false);
    await session.acceptFrame(mockTranslationFrame(1));
    await Future<void>.delayed(Duration.zero);
    expect(session.state, TranslationState.error);
    expect(commands, [TranslationCommand.start, TranslationCommand.stop]);
    await session.stop();
    await Future<void>.delayed(Duration.zero);
    expect(session.state, TranslationState.stopped);
    expect(commands, [TranslationCommand.start, TranslationCommand.stop]);
    await subscription.cancel();
    session.dispose();
  });

  test(
    'exposes commands without generating mock frames for integration',
    () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return call.method == 'overlay.setFrame' ? true : null;
      });
      final session = TranslationSession();
      final commands = <TranslationCommand>[];
      final subscription = session.commands.listen(commands.add);
      await session.start(useMock: false);
      expect(calls, isNot(contains('overlay.setFrame')));
      await session.acceptFrame(mockTranslationFrame(8));
      await session.pause();
      await session.resume();
      await session.stop();
      await Future<void>.delayed(Duration.zero);
      expect(commands, TranslationCommand.values);
      await subscription.cancel();
      session.dispose();
    },
  );

  test(
    'controls enforce transitions and preserve original view on pause',
    () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return call.method == 'overlay.setFrame' ? true : null;
      });
      final session = TranslationSession();
      addTearDown(session.dispose);
      await session.pause();
      expect(session.state, TranslationState.idle);
      await session.start();
      await session.start();
      expect(session.state, TranslationState.running);
      expect(calls.where((c) => c == 'overlay.create'), hasLength(1));
      await session.toggleOriginal();
      expect(calls.last, 'overlay.hide');
      await session.pause();
      expect(session.state, TranslationState.paused);
      final count = calls.length;
      await session.acceptFrame(mockTranslationFrame(10));
      expect(calls.length, count);
      await session.resume();
      await session.toggleOriginal();
      expect(calls.last, 'overlay.show');
      await session.acceptFrame(mockTranslationFrame(0));
      expect(calls.last, 'overlay.show');
      await session.acceptFrame(mockTranslationFrame(2));
      expect(calls.last, 'overlay.setFrame');
      await session.stop();
      expect(session.state, TranslationState.stopped);
      expect(calls.sublist(calls.length - 2), [
        'overlay.hide',
        'overlay.clearFrame',
      ]);
    },
  );

  test('reports native failure and allows a new start', () async {
    var fail = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (fail && call.method == 'overlay.create') {
        throw PlatformException(code: 'overlay_create_failed');
      }
      return call.method == 'overlay.setFrame' ? true : null;
    });
    final session = TranslationSession();
    addTearDown(session.dispose);
    await session.start();
    expect(session.state, TranslationState.error);
    expect(session.errorCode, 'overlay_create_failed');
    fail = false;
    await session.start();
    expect(session.state, TranslationState.running);
    expect(session.errorCode, isNull);
  });

  test(
    'visibility and stale frames do not replace the current frame',
    () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return call.method == 'overlay.setFrame' ? true : null;
      });
      final session = TranslationSession();
      addTearDown(session.dispose);
      await session.start(useMock: false);
      await session.acceptFrame(mockTranslationFrame(5));
      await session.setVisible(false);
      expect(calls.last, 'overlay.hide');
      await session.setVisible(true);
      expect(calls.last, 'overlay.show');
      final count = calls.length;
      await session.acceptFrame(mockTranslationFrame(5));
      await session.acceptFrame(mockTranslationFrame(4));
      expect(calls.length, count);
      await session.stop();
      expect(session.state, TranslationState.stopped);
    },
  );
}
