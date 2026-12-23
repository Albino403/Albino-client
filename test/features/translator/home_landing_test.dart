import 'package:albino_client/features/translator/home_landing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final scenario in [
    (width: 1004.0, sideBySide: true),
    (width: 574.0, sideBySide: true),
    (width: 360.0, sideBySide: false),
  ]) {
    testWidgets('home cards at ${scenario.width}px', (tester) async {
      tester.view.physicalSize = Size(scenario.width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: HomeLanding(onPersonal: () {}, onBroadcast: () {}),
            ),
          ),
        ),
      );
      final personal = tester.getRect(
        find.byKey(const ValueKey('home-personal-card')),
      );
      final broadcast = tester.getRect(
        find.byKey(const ValueKey('home-broadcast-card')),
      );
      expect(personal.overlaps(broadcast), isFalse);
      if (scenario.sideBySide) {
        expect(personal.top, broadcast.top);
        expect(personal.right, lessThan(broadcast.left));
      } else {
        expect(personal.bottom, lessThan(broadcast.top));
      }
      expect(find.text('번역문 음성으로 듣기'), findsOneWidget);
      expect(find.text('접근성'), findsNothing);
      expect(find.text('OBS 연동'), findsNothing);
      expect(find.text('UI 흐름 미리보기'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
