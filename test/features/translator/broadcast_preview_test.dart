import 'package:albino_client/features/translator/broadcast_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('broadcast stays a placeholder without OBS or live controls', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: BroadcastPreview())),
      ),
    );
    expect(find.text('임시 화면'), findsOneWidget);
    expect(find.text('방송 기능은 아직 연결되지 않았어요.'), findsOneWidget);
    expect(find.textContaining('OBS'), findsNothing);
    expect(find.textContaining('http'), findsNothing);
    expect(find.bySubtype<ButtonStyleButton>(), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
