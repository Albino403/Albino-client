import 'dart:async';

import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/features/translation/domain/server_health.dart';
import 'package:albino_client/features/translation/presentation/server_connection_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(WidgetTester tester, CheckServer check) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ServerConnectionSection(check: check)),
        ),
      );

  testWidgets('shows progress and then the server state', (tester) async {
    final response = Completer<ServerHealth>();
    await pump(tester, () => response.future);
    await tester.tap(find.text('연결 확인'));
    await tester.pump();
    expect(find.text('확인 중'), findsOneWidget);
    expect(
      tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
      isNull,
    );

    response.complete(
      const ServerHealth(
        ocrReady: true,
        translatorReady: true,
        usesExampleData: false,
      ),
    );
    await tester.pump();
    expect(find.textContaining('번역할 준비가 됐어요'), findsOneWidget);
    expect(find.text('연결 확인'), findsOneWidget);
  });

  testWidgets('explains an unreachable server and can check again', (
    tester,
  ) async {
    var checks = 0;
    await pump(tester, () async {
      checks++;
      throw const ApiException(code: ApiErrorCode.network, message: 'refused');
    });
    await tester.tap(find.text('연결 확인'));
    await tester.pump();
    expect(find.textContaining('서버가 켜져 있는지'), findsOneWidget);
    expect(find.textContaining('refused'), findsNothing);
    await tester.tap(find.text('연결 확인'));
    await tester.pump();
    expect(checks, 2);
  });

  testWidgets('explains that no address is set', (tester) async {
    await pump(tester, checkConfiguredServer);
    await tester.tap(find.text('연결 확인'));
    await tester.pump();
    expect(find.textContaining('서버 주소가 설정되지 않았어요'), findsOneWidget);
  });

  test('tells which part of the server is not ready', () {
    String message({bool ocr = true, bool translator = true}) =>
        serverHealthMessage(
          ServerHealth(
            ocrReady: ocr,
            translatorReady: translator,
            usesExampleData: true,
          ),
        );
    expect(message(ocr: false), contains('글자 인식'));
    expect(message(translator: false), contains('번역기'));
    expect(message(), contains('테스트용 서버'));
  });
}
