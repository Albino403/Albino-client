import 'package:albino_client/features/translator/accessibility_preview.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(
    WidgetTester tester, {
    bool states = false,
    Size size = const Size(1060, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AccessibilityPreview(showStateExamples: states),
          ),
        ),
      ),
    );
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder toggle(String label) =>
      find.byWidgetPredicate((w) => w is WindowsToggle && w.label == label);

  testWidgets('accessibility toggles only change example states', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('꺼짐 · 예시'), findsNWidgets(2));
    expect(find.textContaining('아직 연결되지 않아'), findsOneWidget);
    expect(find.textContaining('개발 진단'), findsNothing);

    await tap(tester, toggle('음성 자막'));
    expect(find.text('자막 표시 중 · 예시'), findsOneWidget);
    expect(find.text('꺼짐 · 예시'), findsOneWidget);
    await tap(tester, find.text('일시정지'));
    expect(find.text('자막을 잠시 멈췄어요.'), findsOneWidget);
    await tap(tester, find.text('재개'));
    expect(find.text('이 마을에 손님이 온 건 오랜만이라네.'), findsOneWidget);

    await tap(tester, toggle('번역문 음성 읽기 (TTS)'));
    expect(find.text('읽는 중 · 예시'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('caption size and contrast change the preview and overlay', (
    tester,
  ) async {
    const channel = MethodChannel('albino/native');
    final messenger = tester.binding.defaultBinaryMessenger;
    Object? sent;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'overlay.setStyle') sent = call.arguments;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await pump(tester);
    await tap(tester, toggle('음성 자막'));
    TextStyle style() =>
        tester.widget<Text>(find.text('이 마을에 손님이 온 건 오랜만이라네.')).style!;
    expect(style().fontSize, 20);
    expect(style().color, Colors.white);
    await tap(tester, find.text('아주 크게'));
    await tap(tester, toggle('고대비 자막'));
    expect(style().fontSize, 36);
    expect(style().color, isNot(Colors.white));
    expect(sent, {'textScale': 1.8, 'highContrast': true});
    expect(find.textContaining('적용하지 못했어요'), findsNothing);
  });

  testWidgets('tells the user when the overlay rejects the style', (
    tester,
  ) async {
    const channel = MethodChannel('albino/native');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'overlay.setStyle') {
        throw PlatformException(code: 'invalid_style');
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await pump(tester);
    await tap(tester, find.text('크게'));
    expect(find.textContaining('적용하지 못했어요'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [574.0, 1060.0]) {
    testWidgets('every state fits a $width wide page', (tester) async {
      await pump(tester, states: true, size: Size(width, 800));
      await tap(tester, find.text('아주 크게'));
      for (final (label, message) in [
        ('소리 듣는 중', '소리를 듣고 있어요.'),
        ('자막 표시 중', '이 마을에 손님이 온 건 오랜만이라네.'),
        ('소리 오류', '소리를 가져올 수 없어요. 소리 출력 장치를 확인해 주세요.'),
        ('번역문 대기 중', '읽을 번역문을 기다리고 있어요.'),
        ('읽는 중', '환영합니다, 모험가님!'),
        ('재생 오류', '음성을 재생할 수 없어요. 소리 출력 장치를 확인해 주세요.'),
      ]) {
        await tap(tester, find.text(label));
        expect(find.text(message), findsOneWidget);
        expect(tester.takeException(), isNull, reason: label);
      }
      await tap(tester, find.text('다시 시도').first);
      expect(find.text('자막 표시 중 · 예시'), findsOneWidget);
    });
  }
}
