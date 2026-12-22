import 'package:albino_client/features/translator/translation_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
