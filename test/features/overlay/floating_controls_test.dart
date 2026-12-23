import 'dart:async';

import 'package:albino_client/features/overlay/floating_controls.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/speech/speech_reader.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('albino/native');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('shows, updates and closes the control window', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'overlay.setFrame' ? true : null;
    });
    final session = TranslationSession();
    final floating = FloatingControls(session);
    await floating.setVisible(true);
    expect(floating.visible, isTrue);
    expect(calls.take(3).map((c) => c.method), [
      'controlWindow.update',
      'controlWindow.sync',
      'controlWindow.show',
    ]);
    await session.handleCommand('start');
    await Future<void>.delayed(Duration.zero);
    expect(
      calls.any(
        (c) => c.method == 'controlWindow.update' && c.arguments == 'running',
      ),
      isTrue,
    );
    floating.windowClosed();
    expect(floating.visible, isFalse);
    floating.dispose();
    session.dispose();
  });

  test(
    'synchronizes changes made while the control window is opening',
    () async {
      final gate = Completer<void>();
      final snapshots = <Map<Object?, Object?>>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'controlWindow.sync') {
          snapshots.add(Map<Object?, Object?>.from(call.arguments as Map));
        }
        if (call.method == 'controlWindow.show') await gate.future;
        return call.method == 'overlay.setFrame' ? true : null;
      });
      final session = TranslationSession();
      final floating = FloatingControls(session);
      addTearDown(() {
        floating.dispose();
        session.dispose();
      });
      await session.start(useMock: false);
      final showing = floating.setVisible(true);
      await Future<void>.delayed(Duration.zero);
      await session.pause();
      await session.toggleOriginal();
      gate.complete();
      await showing;
      expect(snapshots.last['state'], 'paused');
      expect(snapshots.last['original'], isTrue);
      expect(snapshots.last['busy'], isFalse);
    },
  );

  test('tells the control window whether reading aloud is on', () async {
    final speech = <Object?>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'controlWindow.sync') {
        speech.add((call.arguments as Map)['speech']);
      }
      return null;
    });
    final session = TranslationSession();
    final reader = SpeechReader();
    final floating = FloatingControls(session, speech: reader);
    addTearDown(() {
      floating.dispose();
      reader.dispose();
      session.dispose();
    });
    await floating.setVisible(true);
    reader
      ..start()
      ..speed = SpeechSpeed.fast;
    await Future<void>.delayed(Duration.zero);
    await reader.stop();
    await Future<void>.delayed(Duration.zero);
    expect(speech, [false, true, false]);
  });

  test('hides after a stop request arrives while opening', () async {
    final gate = Completer<void>();
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'controlWindow.show') await gate.future;
      return null;
    });
    final session = TranslationSession();
    final floating = FloatingControls(session);
    addTearDown(() {
      floating.dispose();
      session.dispose();
    });
    final showing = floating.setVisible(true);
    await Future<void>.delayed(Duration.zero);
    await floating.setVisible(false);
    gate.complete();
    await showing;
    expect(floating.visible, isFalse);
    expect(calls.last, 'controlWindow.hide');
  });

  test('sends a session state that changes while showing', () async {
    final updates = <Object?>[];
    late final TranslationSession session;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'controlWindow.update') updates.add(call.arguments);
      if (call.method == 'controlWindow.show') {
        await session.start(useMock: false);
      }
      return null;
    });
    session = TranslationSession();
    final floating = FloatingControls(session);
    addTearDown(() {
      floating.dispose();
      session.dispose();
    });
    await floating.setVisible(true);
    expect(floating.visible, isTrue);
    expect(session.state, TranslationState.running);
    expect(updates, ['idle', 'running']);
  });
}
