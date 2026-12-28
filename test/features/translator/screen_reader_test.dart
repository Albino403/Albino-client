import 'dart:ui' show Tristate;

import 'package:albino_client/features/broadcast/broadcast_controller.dart';
import 'package:albino_client/features/broadcast/broadcast_screen.dart';
import 'package:albino_client/features/speech/speech_reader.dart';
import 'package:albino_client/features/translator/compact_translator.dart';
import 'package:albino_client/features/translator/speech_section.dart';
import 'package:albino_client/features/translator/translation_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(1280, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: child));
    await tester.pumpAndSettle();
  }

  /// Everything a screen reader is given, in reading order.
  List<SemanticsData> readingOrder(WidgetTester tester) => [
    for (final node in tester.semantics.simulatedAccessibilityTraversal())
      node.getSemanticsData(),
  ];

  SemanticsData button(WidgetTester tester, String label) => readingOrder(
    tester,
  ).singleWhere((data) => data.label == label && data.flagsCollection.isButton);

  testWidgets('only the open section is reported as selected', (tester) async {
    await pump(tester, const CompactTranslator(isDevelopment: false));
    // An explicit false is read as "selected" by the Windows engine.
    expect(button(tester, '홈').flagsCollection.isSelected, Tristate.isTrue);
    for (final label in ['개인 번역', '방송', '설정']) {
      expect(
        button(tester, label).flagsCollection.isSelected,
        Tristate.none,
        reason: label,
      );
    }
  });

  testWidgets('home reads one mode card completely before the next', (
    tester,
  ) async {
    await pump(tester, const CompactTranslator(isDevelopment: false));
    final labels = [for (final data in readingOrder(tester)) data.label];
    final order = [
      '화면 속 글자를 한국어로 번역',
      '문맥 기반 AI 번역',
      '개인 번역 시작하기',
      '알비노에서 바로 쓰는 방송 기능',
      '방송 시작하기',
    ].map(labels.indexOf).toList();
    expect(order, isNot(contains(-1)));
    expect(order, [...order]..sort());
  });

  testWidgets('a chosen option is part of its button', (tester) async {
    final reader = SpeechReader();
    addTearDown(reader.dispose);
    await pump(tester, SpeechSettingsDialog(speech: reader));
    await tester.tap(find.text('빠르게'));
    await tester.pumpAndSettle();
    expect(button(tester, '빠르게').flagsCollection.isSelected, Tristate.isTrue);
    expect(button(tester, '보통').flagsCollection.isSelected, Tristate.none);
  });

  testWidgets('reading aloud can be turned on with the keyboard alone', (
    tester,
  ) async {
    addTearDown(SpeechReader.shared.stop);
    await pump(tester, const CompactTranslator(isDevelopment: false));
    Future<void> tabTo(String label) async {
      for (var i = 0; i < 30; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        if (readingOrder(tester).any(
          (data) =>
              data.label == label &&
              data.flagsCollection.isFocused == Tristate.isTrue,
        )) {
          return;
        }
      }
      fail('$label was not reached');
    }

    Tristate toggled() => readingOrder(tester)
        .singleWhere(
          (data) =>
              data.label == '번역문 음성으로 듣기' &&
              data.flagsCollection.isToggled != Tristate.none,
        )
        .flagsCollection
        .isToggled;

    await tabTo('개인 번역');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(toggled(), Tristate.isFalse);
    await tabTo('번역문 음성으로 듣기');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(toggled(), Tristate.isTrue);
    expect(SpeechReader.shared.isOn, isTrue);
  });

  testWidgets('fields and menus have Korean names', (tester) async {
    await pump(
      tester,
      const TranslationSettingsDialog(
        initial: TranslationSettings(),
        showDiagnostics: false,
      ),
    );
    List<String> names() => [
      for (final data in readingOrder(tester))
        '${data.label} ${data.tooltip} ${data.hint}',
    ];
    for (final name in ['원본 언어 선택', '번역 글자 크기 선택', '배경 불투명도 선택']) {
      expect(names(), contains(contains(name)));
    }
    expect(names(), everyElement(isNot(contains('Show menu'))));
    Iterable<String> fields() => [
      for (final data in readingOrder(tester))
        if (data.flagsCollection.isTextField) data.label,
    ];
    expect(fields(), [contains('글자 색상'), contains('배경색'), contains('서버 주소')]);

    final broadcast = BroadcastController();
    addTearDown(broadcast.dispose);
    await pump(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: BroadcastScreen(
            controller: broadcast,
            loadTargets: () async => const [],
          ),
        ),
      ),
    );
    expect(fields(), [contains('송출 주소'), contains('스트림 키')]);
  });
}
