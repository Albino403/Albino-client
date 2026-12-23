import 'package:albino_client/features/speech/speech_reader.dart';
import 'package:albino_client/features/translator/overlay_style_section.dart';
import 'package:albino_client/features/translator/speech_section.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const channel = MethodChannel('albino/native');

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );

  void mock(WidgetTester tester, Object? Function(MethodCall call) handler) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => handler(call));
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  Finder toggle(String label) =>
      find.byWidgetPredicate((w) => w is WindowsToggle && w.label == label);

  testWidgets('turns reading on and previews the chosen speed', (tester) async {
    final spoken = <Object?>[];
    mock(tester, (call) {
      if (call.method == 'speech.speak') spoken.add(call.arguments);
      return call.method == 'speech.isSpeaking' ? false : null;
    });
    final reader = SpeechReader();
    addTearDown(reader.dispose);
    await pump(tester, SpeechSection(speech: reader));

    await tester.tap(find.text('음성 설정'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('빠르게'));
    await tester.pump();
    await tester.tap(find.text('미리 듣기'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(spoken, [
      {'text': '환영합니다, 모험가님!', 'rate': SpeechSpeed.fast.rate},
    ]);
    expect(reader.isOn, isFalse);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();

    await tester.tap(toggle('번역문 음성으로 듣기'));
    await tester.pump();
    expect(reader.isOn, isTrue);
    await tester.tap(toggle('번역문 음성으로 듣기'));
    await tester.pump();
    expect(reader.isOn, isFalse);
  });

  testWidgets('tells how to add a missing Korean voice', (tester) async {
    var missing = true;
    mock(tester, (call) {
      if (missing && call.method == 'speech.speak') {
        throw PlatformException(code: SpeechReader.voiceMissing);
      }
      return call.method == 'speech.isSpeaking' ? false : null;
    });
    final reader = SpeechReader();
    addTearDown(reader.dispose);
    await pump(tester, SpeechSection(speech: reader));
    reader
      ..start()
      ..showSentences(['번역문']);
    await tester.pumpAndSettle();
    expect(find.textContaining('한국어 음성을 추가'), findsOneWidget);
    missing = false;
    await tester.tap(find.text('다시 시도'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.textContaining('한국어 음성을 추가'), findsNothing);
    expect(find.text('새로 번역된 문장을 소리로 읽어줘요.'), findsOneWidget);
  });

  testWidgets('text size and contrast change the overlay', (tester) async {
    Object? sent;
    var failing = false;
    mock(tester, (call) {
      if (failing) throw PlatformException(code: 'invalid_style');
      if (call.method == 'overlay.setStyle') sent = call.arguments;
      return null;
    });
    await pump(tester, const OverlayStyleSection());
    await tester.tap(find.text('아주 크게'));
    await tester.pump();
    await tester.tap(toggle('고대비 글자'));
    await tester.pumpAndSettle();
    expect(sent, {'textScale': 1.8, 'highContrast': true});
    expect(find.textContaining('적용하지 못했어요'), findsNothing);
    failing = true;
    await tester.tap(find.text('크게'));
    await tester.pumpAndSettle();
    expect(find.textContaining('적용하지 못했어요'), findsOneWidget);
  });
}
