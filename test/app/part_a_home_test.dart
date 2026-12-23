import 'dart:convert';

import 'package:albino_client/app/part_a_home.dart';
import 'package:albino_client/core/config/app_config.dart';
import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final _onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwAD'
  'hgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  const methodChannel = MethodChannel(NativeChannel.channelName);
  final calls = <MethodCall>[];
  String? readFrameError;

  Map<String, Object?> rect(int width, int height) => {
    'x': 0,
    'y': 0,
    'width': width,
    'height': height,
  };

  Future<void> pumpApp(WidgetTester tester) async {
    calls.clear();
    readFrameError = null;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      methodChannel,
      (call) async {
        calls.add(call);
        switch (call.method) {
          case 'capture.listTargets':
            return [
              {
                'kind': 'window',
                'handle': 42,
                'title': 'Game',
                ...rect(1280, 720),
                'dpi': 96,
                'isPrimary': false,
              },
            ];
          case 'capture.readFrame':
            if (readFrameError case final code?) {
              throw PlatformException(code: code);
            }
            return {
              'frameId': 1,
              'imageBytes': _onePixelPng,
              'frameWidth': 1280,
              'frameHeight': 720,
              'region': rect(1280, 720),
              'targetHandle': 42,
              'targetBounds': rect(1280, 720),
              'dpi': 96,
            };
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        methodChannel,
        null,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const PartAHome(
          config: AppConfig(
            environment: AppEnvironment.production,
            apiBaseUrl: null,
          ),
        ),
      ),
    );
  }

  Future<void> openRegionPicker(WidgetTester tester) async {
    await tester.tap(find.text('번역 시작'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('동의하고 계속'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Game'));
    await tester.pump();
    await tester.pump();
  }

  Iterable<String> methods() => calls.map((call) => call.method);

  testWidgets('does not capture anything without consent', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('번역 시작'));
    await tester.pumpAndSettle();
    expect(find.text('번역하려면 화면을 서버로 보내야 해요'), findsOneWidget);

    await tester.tap(find.text('나중에'));
    await tester.pumpAndSettle();
    expect(find.text('번역 시작'), findsOneWidget);
    expect(calls, isEmpty);
  });

  testWidgets('translates the dragged region of the selected window', (
    tester,
  ) async {
    await pumpApp(tester);
    await openRegionPicker(tester);
    expect(find.text('전체 화면 번역'), findsOneWidget);

    final preview = tester.getRect(find.byKey(const Key('region-preview')));
    await tester.dragFrom(
      preview.topLeft + Offset(preview.width / 4, preview.height / 2),
      Offset(preview.width / 2, preview.height / 4),
    );
    await tester.pump();
    calls.clear();
    await tester.tap(find.text('이 영역 번역'));
    await tester.pump();
    await tester.pump();

    final arguments = calls.single.arguments as Map<Object?, Object?>;
    expect(arguments['region'], {
      'x': 320,
      'y': 360,
      'width': 640,
      'height': 180,
    });
    // 서버 주소가 없으면 전송하지 않고 이유를 안내한다.
    expect(find.text('번역 중단'), findsOneWidget);
    expect(find.textContaining('서버 주소가 설정되지 않았어요'), findsOneWidget);

    await tester.tap(find.text('번역 끄기'));
    await tester.pump();
    expect(find.text('전체 화면 번역'), findsOneWidget);
  });

  testWidgets('changes the target while translating', (tester) async {
    await pumpApp(tester);
    await openRegionPicker(tester);
    await tester.tap(find.text('전체 화면 번역'));
    await tester.pump();
    await tester.pump();
    calls.clear();

    await tester.tap(find.text('대상 변경'));
    await tester.pumpAndSettle();
    expect(find.text('번역할 화면을 선택하세요'), findsOneWidget);
    expect(methods(), ['capture.stop', 'capture.listTargets']);
  });

  testWidgets('keeps the selected source language', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('자동 감지'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('영어').last);
    await tester.pumpAndSettle();
    expect(find.text('영어'), findsOneWidget);
    expect(find.text('자동 감지'), findsNothing);
  });

  testWidgets('asks again before recording sound', (tester) async {
    await pumpApp(tester);
    await openRegionPicker(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.text('처음으로'));
    await tester.pumpAndSettle();
    calls.clear();

    await tester.tap(find.text('영상 자막'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('번역 시작'));
    await tester.pumpAndSettle();
    expect(find.text('번역하려면 소리를 서버로 보내야 해요'), findsOneWidget);
    await tester.tap(find.text('나중에'));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);

    await tester.tap(find.text('번역 시작'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('동의하고 계속'));
    await tester.pumpAndSettle();
    // 서버 주소가 없으면 소리도 수집하지 않는다.
    expect(find.textContaining('서버 주소가 설정되지 않았어요'), findsOneWidget);
    expect(calls, isEmpty);
  });

  testWidgets('shows screen and sound translation together', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('둘 다'));
    await tester.pumpAndSettle();
    await openRegionPicker(tester);
    expect(find.text('영상 자막'), findsNothing);
    await tester.tap(find.text('전체 화면 번역'));
    await tester.pump();
    await tester.pump();
    expect(find.text('번역 중단'), findsOneWidget);
    expect(find.text('자막 다시 시도'), findsOneWidget);

    await tester.tap(find.text('번역 끄기'));
    await tester.pump();
    expect(find.text('전체 화면 번역'), findsOneWidget);
  });

  testWidgets('does not save history by default', (tester) async {
    await pumpApp(tester);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

    await tester.tap(find.text('기록'));
    await tester.pumpAndSettle();
    expect(find.text('저장한 번역이 없어요.'), findsOneWidget);
  });

  testWidgets('returns to the target list when the window closes', (
    tester,
  ) async {
    await pumpApp(tester);
    await openRegionPicker(tester);

    readFrameError = 'capture_target_closed';
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();

    expect(find.textContaining('선택한 창이 닫혔어요'), findsOneWidget);
    expect(find.text('번역할 화면을 선택하세요'), findsOneWidget);
    expect(methods(), contains('capture.stop'));
  });

  testWidgets('stops capturing when leaving the screen', (tester) async {
    await pumpApp(tester);
    await openRegionPicker(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(methods().last, 'capture.listTargets');
    expect(methods(), contains('capture.stop'));

    await tester.tap(find.text('처음으로'));
    await tester.pumpAndSettle();
    calls.clear();
    await tester.pump(const Duration(seconds: 2));
    expect(calls, isEmpty);
    expect(find.text('번역 시작'), findsOneWidget);
  });
}
