import 'package:albino_client/features/translator/translation_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('small window keeps preview and footer usable', (tester) async {
    tester.view.physicalSize = const Size(360, 464);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TranslationSettingsDialog(
            initial: TranslationSettings(fontSize: 32),
            showDiagnostics: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final reset = tester.getRect(find.text('초기화'));
    final cancel = tester.getRect(find.text('취소'));
    final apply = tester.getRect(find.text('적용'));
    expect(reset.overlaps(cancel), isFalse);
    expect(cancel.overlaps(apply), isFalse);
    expect(apply.right, lessThanOrEqualTo(360));
    await tester.ensureVisible(
      find.byKey(const ValueKey('settings-preview-text')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('초기화'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('preview, apply, cancel, reset and invalid colors', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var applied = const TranslationSettings();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              final result = await showDialog<TranslationSettings>(
                context: context,
                builder: (_) => TranslationSettingsDialog(
                  initial: applied,
                  showDiagnostics: false,
                ),
              );
              if (result != null) applied = result;
            },
            child: const Text('열기'),
          ),
        ),
      ),
    );

    Future<void> open() async {
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
    }

    final colorField = find.byKey(const ValueKey('settings-text-color'));
    final preview = find.byKey(const ValueKey('settings-preview-text'));
    await open();
    await tester.tap(find.byKey(const ValueKey('settings-source')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('영어').last);
    await tester.pumpAndSettle();
    expect(find.text('미리보기 · 영어 → 한국어'), findsOneWidget);
    expect(
      tester
          .getRect(find.byKey(const ValueKey('settings-preview-languages')))
          .overlaps(tester.getRect(preview)),
      isFalse,
    );
    Future<void> choose(String key, String label) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    // A language is never translated to itself.
    await choose('settings-target', '일본어');
    expect(find.text('미리보기 · 영어 → 일본어'), findsOneWidget);
    await choose('settings-source', '일본어');
    expect(find.text('미리보기 · 일본어 → 한국어'), findsOneWidget);
    await choose('settings-target', '일본어');
    expect(find.text('미리보기 · 자동 감지 → 일본어'), findsOneWidget);
    await choose('settings-target', '한국어');
    await choose('settings-source', '한국어');
    expect(find.text('미리보기 · 한국어 → 일본어'), findsOneWidget);
    await choose('settings-target', '한국어');
    expect(find.text('미리보기 · 자동 감지 → 한국어'), findsOneWidget);
    await choose('settings-source', '영어');
    await tester.tap(find.byKey(const ValueKey('settings-font-size')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('24 px').last);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(preview).style!.fontSize, 24);
    await tester.tap(find.byKey(const ValueKey('settings-opacity')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('50 %').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('배경색 선택'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('보라'));
    await tester.pumpAndSettle();
    await tester.enterText(colorField, '#FF0000');
    await tester.pump();
    expect(tester.widget<Text>(preview).style!.color, const Color(0xffff0000));
    await tester.enterText(colorField, '#bad');
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '적용'))
          .onPressed,
      isNull,
    );
    await tester.enterText(colorField, '#FF0000');
    await tester.pump();
    await tester.tap(find.text('적용'));
    await tester.pumpAndSettle();
    expect(applied.textColor, const Color(0xffff0000));
    expect(applied.backgroundColor, const Color(0xff5755e7));
    expect(applied.opacity, 0.5);
    expect(applied.fontSize, 24);
    expect(applied.source, '영어');

    await open();
    await tester.enterText(
      find.byKey(const ValueKey('settings-background-color')),
      '#FFFFFF',
    );
    await tester.enterText(colorField, '#FFFFFF');
    await tester.tap(find.byKey(const ValueKey('settings-opacity')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('100 %').last);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-contrast-warning')),
      findsOneWidget,
    );
    await tester.enterText(colorField, '#00FF00');
    await tester.pump();
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(applied.textColor, const Color(0xffff0000));

    await open();
    await tester.tap(find.text('초기화'));
    await tester.pump();
    expect(tester.widget<Text>(preview).style!.color, Colors.white);
    await tester.tap(find.text('적용'));
    await tester.pumpAndSettle();
    expect(applied.textColor, Colors.white);
  });
}
