import 'dart:async';

import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/features/translation/data/server_address.dart';
import 'package:albino_client/features/translation/data/server_token_store.dart';
import 'package:albino_client/features/translation/domain/server_health.dart';
import 'package:albino_client/features/translation/presentation/server_connection_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
      tester
          .widget<OutlinedButton>(
            find.ancestor(
              of: find.text('확인 중'),
              matching: find.byType(OutlinedButton),
            ),
          )
          .onPressed,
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

  testWidgets('saves and deletes the access token without showing it', (
    tester,
  ) async {
    const channel = MethodChannel(NativeChannel.channelName);
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final server = Uri.parse('https://school.example');
    final tokens = ServerTokenStore();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ServerConnectionSection(server: server, tokens: tokens),
        ),
      ),
    );
    final field = find.byKey(const ValueKey('server-token'));
    final save = find.byKey(const ValueKey('server-token-save'));
    expect(tester.widget<TextField>(field).obscureText, isTrue);

    await tester.enterText(field, 'not valid');
    await tester.tap(save);
    await tester.pump();
    expect(find.textContaining('공백 없는'), findsOneWidget);
    expect(calls, isEmpty);

    await tester.enterText(field, ' secret ');
    await tester.tap(save);
    await tester.pump();
    await tester.pump();
    expect(tokens.tokenFor(server), 'secret');
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(find.textContaining('저장한 토큰이 있어요'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('server-token-delete')));
    await tester.pump();
    await tester.pump();
    expect(tokens.tokenFor(server), isNull);
    expect(calls.map((call) => call.method), [
      'serverToken.write',
      'serverToken.delete',
    ]);
  });

  testWidgets('saves a new address and checks it right away', (tester) async {
    const channel = MethodChannel(NativeChannel.channelName);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final address = ServerAddress(initial: Uri.parse('http://10.0.0.1:8000'));
    final checked = <Uri?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ServerConnectionSection(
            address: address,
            tokens: ServerTokenStore(),
            check: () async {
              checked.add(address.current);
              return const ServerHealth(
                ocrReady: true,
                translatorReady: true,
                usesExampleData: false,
              );
            },
          ),
        ),
      ),
    );
    final field = find.byKey(const ValueKey('server-address'));
    expect(
      tester.widget<TextField>(field).controller!.text,
      'http://10.0.0.1:8000',
    );

    await tester.enterText(field, '192.168.1.2:8000');
    await tester.tap(find.byKey(const ValueKey('server-address-save')));
    await tester.pumpAndSettle();
    final saved = Uri.parse('http://192.168.1.2:8000');
    expect(address.current, saved);
    expect(checked, [saved]);
    expect(tester.widget<TextField>(field).controller!.text, saved.toString());
    expect(find.textContaining('번역할 준비가 됐어요'), findsOneWidget);
  });

  testWidgets('a new address replaces a check that is still running', (
    tester,
  ) async {
    const channel = MethodChannel(NativeChannel.channelName);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final first = Uri.parse('http://10.0.0.1:8000');
    final saved = Uri.parse('http://192.168.1.2:8000');
    final address = ServerAddress(initial: first);
    final responses = {
      first: Completer<ServerHealth>(),
      saved: Completer<ServerHealth>(),
    };
    final checked = <Uri?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ServerConnectionSection(
            address: address,
            tokens: ServerTokenStore(),
            check: () {
              checked.add(address.current);
              return responses[address.current]!.future;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('연결 확인'));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('server-address')),
      '192.168.1.2:8000',
    );
    await tester.tap(find.byKey(const ValueKey('server-address-save')));
    await tester.pumpAndSettle();
    expect(checked, [first, saved]);

    // The old address fails late. Its result must not be shown.
    responses[first]!.completeError(
      const ApiException(code: ApiErrorCode.network, message: ''),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('서버에 연결할 수 없어요'), findsNothing);
    expect(find.text('확인 중'), findsOneWidget);

    responses[saved]!.complete(
      const ServerHealth(
        ocrReady: true,
        translatorReady: true,
        usesExampleData: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('번역할 준비가 됐어요'), findsOneWidget);
    expect(find.text('연결 확인'), findsOneWidget);
  });

  testWidgets('does not save a wrong address', (tester) async {
    final first = Uri.parse('http://10.0.0.1:8000');
    final address = ServerAddress(initial: first);
    var checks = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ServerConnectionSection(
            address: address,
            check: () async {
              checks++;
              throw const ApiException(code: ApiErrorCode.network, message: '');
            },
          ),
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('server-address')),
      'bad host',
    );
    await tester.tap(find.byKey(const ValueKey('server-address-save')));
    await tester.pump();
    expect(find.textContaining('주소 형식이 맞지 않아요'), findsOneWidget);
    expect(address.current, first);
    expect(checks, 0);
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
