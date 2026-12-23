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
              child: HomeLanding(
                onPersonal: () {},
                onBroadcast: () {},
                onAccessibility: () {},
              ),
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
      final accessibility = tester.getRect(
        find.byKey(const ValueKey('home-accessibility-card')),
      );
      expect(personal.overlaps(broadcast), isFalse);
      expect(broadcast.overlaps(accessibility), isFalse);
      if (scenario.width == 1004) expect(personal.top, accessibility.top);
      if (scenario.sideBySide) {
        expect(personal.top, broadcast.top);
        expect(personal.right, lessThan(broadcast.left));
      } else {
        expect(personal.bottom, lessThan(broadcast.top));
      }
      expect(find.text('청각장애인을 위한 음성 자막'), findsOneWidget);
      expect(find.text('OBS 연동'), findsNothing);
      expect(find.text('UI 흐름 미리보기'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
