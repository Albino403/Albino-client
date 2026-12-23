import 'package:albino_client/features/translator/accessibility_preview.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('accessibility toggles only change example states', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: AccessibilityPreview()),
        ),
      ),
    );
    expect(find.text('꺼짐 · 예시'), findsNWidgets(2));
    expect(find.textContaining('아직 연결되지 않아'), findsOneWidget);

    await tester.tap(find.byType(WindowsToggle).first);
    await tester.pumpAndSettle();
    expect(find.text('자막 표시 상태 · 예시'), findsOneWidget);
    expect(find.text('꺼짐 · 예시'), findsOneWidget);

    await tester.tap(find.byType(WindowsToggle).last);
    await tester.pumpAndSettle();
    expect(find.text('읽는 중 상태 · 예시'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
