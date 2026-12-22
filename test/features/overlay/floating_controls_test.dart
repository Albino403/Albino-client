import 'package:albino_client/features/overlay/floating_controls.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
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
    expect(calls.take(2).map((c) => c.method), [
      'controlWindow.update',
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
