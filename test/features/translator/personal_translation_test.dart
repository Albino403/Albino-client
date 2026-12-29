import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/features/captions/data/audio_stream_api.dart';
import 'package:albino_client/features/captions/domain/caption.dart';
import 'package:albino_client/features/settings/data/settings_store.dart';
import 'package:albino_client/features/settings/domain/app_settings.dart';
import 'package:albino_client/features/settings/domain/translation_mode.dart';
import 'package:albino_client/features/translation/domain/screen_translation.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:albino_client/features/translator/capture_preview.dart';
import 'package:albino_client/features/translator/compact_translator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final _onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwAD'
  'hgGAWjR9awAAAABJRU5ErkJggg==',
);

Map<String, Object> _rect(int width, int height) => {
  'x': 0,
  'y': 0,
  'width': width,
  'height': height,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const tick = Duration(milliseconds: 700);
  const channel = MethodChannel(NativeChannel.channelName);
  final calls = <MethodCall>[];
  final errors = <String, String>{};
  late List<Object> targets;
  ApiException? serverError;
  var requests = 0;
  TranslationOptions? sentOptions;
  var minimized = false;
  var exclusiveFullscreen = false;
  var black = false;
  Map<String, Object?> stream = const {};
  String? language;
  late List<StreamController<Caption>> audio;
  ApiException? audioError;

  Map<String, Object> target(String kind, int handle, String title) => {
    'kind': kind,
    'handle': handle,
    'title': title,
    ..._rect(1280, 720),
    'dpi': 96,
    'isPrimary': false,
  };

  Iterable<String> methods() => calls.map((call) => call.method);

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(1280, 800),
    AppSettings initialSettings = const AppSettings(),
    Directory? dataDirectory,
  }) async {
    calls.clear();
    errors.clear();
    serverError = null;
    requests = 0;
    minimized = false;
    exclusiveFullscreen = false;
    black = false;
    stream = const {};
    language = 'en';
    audio = [];
    audioError = null;
    targets = [
      target('window', 42, 'Game'),
      target('window', 43, 'Movie'),
      target('monitor', 7, 'Monitor'),
    ];
    var frameId = 0;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final messenger = tester.binding.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (errors[call.method] case final code?) {
        throw PlatformException(code: code);
      }
      switch (call.method) {
        case 'capture.listTargets':
          return targets;
        case 'capture.readFrame':
          return {
            'frameId': ++frameId,
            'imageBytes': _onePixelPng,
            'frameWidth': 1280,
            'frameHeight': 720,
            'region': (call.arguments as Map)['region'] ?? _rect(1280, 720),
            'targetHandle': 42,
            'targetBounds': _rect(1280, 720),
            'dpi': 96,
            'black': black,
          };
        case 'overlay.setFrame':
          return true;
        case 'stream.status':
          return stream;
        case 'overlay.getStatus':
          return {
            'state': 'suspended',
            'minimized': minimized,
            'exclusiveFullscreen': exclusiveFullscreen,
          };
      }
      return null;
    });
    await tester.pumpWidget(
      MaterialApp(
        home: CompactTranslator(
          isDevelopment: false,
          initialSettings: initialSettings,
          dataDirectory: dataDirectory,
          connectAudio: (_) async {
            if (audioError case final error?) throw error;
            final captions = StreamController<Caption>();
            audio.add(captions);
            return AudioConnection(
              captions: captions.stream,
              send: (_) {},
              close: () async {},
            );
          },
          translate:
              ({
                required frameId,
                required sessionId,
                required jpegBytes,
                required options,
              }) async {
                requests++;
                sentOptions = options;
                if (serverError case final error?) throw error;
                return ScreenTranslation(
                  frameId: frameId,
                  skipped: false,
                  blocks: [
                    RecognizedText(
                      text: 'Start',
                      translatedText: '게임 시작',
                      confidence: .9,
                      box: const TextBox(x: 10, y: 20, width: 200, height: 40),
                      cached: false,
                      language: language,
                    ),
                  ],
                );
              },
        ),
      ),
    );
    if (size.width >= 850) {
      await tester.tap(find.byKey(const ValueKey('nav-personal')));
      await tester.pumpAndSettle();
    }
  }

  Future<void> pick(WidgetTester tester, String title) async {
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('target-start')));
    await tester.pumpAndSettle();
  }

  Future<void> start(WidgetTester tester) async {
    await tester.tap(find.text('번역 시작'));
    await tester.pumpAndSettle();
    await pick(tester, 'Game');
    await tester.tap(find.text('동의하고 계속'));
    await tester.pumpAndSettle();
  }

  testWidgets('nothing is captured or sent without consent', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('번역 시작'));
    await tester.pumpAndSettle();
    await pick(tester, 'Game');
    expect(find.text('번역하려면 화면을 서버로 보내야 해요'), findsOneWidget);
    await tester.tap(find.text('나중에'));
    await tester.pumpAndSettle();
    await tester.pump(tick);
    expect(methods(), ['capture.listTargets']);
    expect(requests, 0);

    // The region dialog also captures, so it asks again.
    await tester.tap(find.text('선택 영역 번역'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('나중에'));
    await tester.pumpAndSettle();
    expect(methods(), isNot(contains('capture.start')));
  });

  for (final size in const [Size(1280, 800), Size(360, 464)]) {
    testWidgets('shows real translations at $size', (tester) async {
      await pumpApp(tester, size: size);
      await start(tester);
      expect(
        calls.firstWhere((c) => c.method == 'overlay.attach').arguments,
        '42',
      );
      final frame = calls.firstWhere((c) => c.method == 'overlay.setFrame');
      final item = ((frame.arguments as Map)['items'] as List).single as Map;
      expect(item['translatedText'], '게임 시작');
      expect(find.textContaining('Start', skipOffstage: false), findsWidgets);
      expect(find.text('게임 시작', skipOffstage: false), findsWidgets);
      expect(find.textContaining('예시'), findsNothing);
      expect(find.textContaining('테스트'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in const [Size(1280, 800), Size(360, 464)]) {
    for (final (code, label) in const [
      ('ja', '자동 감지 · 일본어 → 한국어'),
      ('und', '자동 감지 → 한국어'),
      (null, '자동 감지 → 한국어'),
    ]) {
      testWidgets('shows the detected language $code at $size', (tester) async {
        await pumpApp(tester, size: size);
        language = code;
        await start(tester);
        expect(find.text(label), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a chosen language is not replaced by detection', (tester) async {
    await pumpApp(tester);
    language = 'ja';
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-source')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('영어').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('적용'));
    await tester.pumpAndSettle();
    await start(tester);
    expect(find.text('영어 → 한국어'), findsOneWidget);
  });

  testWidgets('translates from Japanese when it is chosen', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-source')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('일본어').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('적용'));
    await tester.pumpAndSettle();
    await start(tester);
    expect(find.text('일본어 → 한국어'), findsOneWidget);
    expect(sentOptions?.source, SourceLanguage.japanese);
  });

  Future<void> choose(WidgetTester tester, Finder field, String item) async {
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    await tester.tap(field);
    await tester.pumpAndSettle();
    final option = find.text(item, skipOffstage: false).last;
    await tester.ensureVisible(option);
    await tester.pumpAndSettle();
    await tester.tap(option);
    await tester.pumpAndSettle();
  }

  Future<void> apply(WidgetTester tester) async {
    await tester.ensureVisible(find.text('적용'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('적용'));
    await tester.pumpAndSettle();
  }

  testWidgets('translates into Japanese when it is chosen', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    await choose(tester, find.byTooltip('번역 언어 선택'), '일본어');
    await apply(tester);
    await start(tester);
    expect(sentOptions?.target, TargetLanguage.japanese);
    expect(sentOptions?.source, SourceLanguage.automatic);
    expect(find.textContaining('→ 일본어'), findsWidgets);
  });

  testWidgets('translates Korean into Japanese', (tester) async {
    // 번역 언어가 일본어면 서버가 한국어 인식 모델로 읽는다 (#138)
    await pumpApp(tester);
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    await choose(tester, find.byKey(const ValueKey('settings-source')), '한국어');
    await choose(tester, find.byTooltip('번역 언어 선택'), '일본어');
    await apply(tester);
    await start(tester);
    expect(sentOptions?.source, SourceLanguage.korean);
    expect(sentOptions?.target, TargetLanguage.japanese);
  });

  testWidgets('Japanese into Japanese is sent as detection', (tester) async {
    // 서버는 같은 언어 번역을 거절한다 (#136)
    await pumpApp(tester);
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    await choose(tester, find.byKey(const ValueKey('settings-source')), '일본어');
    await choose(tester, find.byTooltip('번역 언어 선택'), '일본어');
    await apply(tester);
    await start(tester);
    expect(sentOptions?.target, TargetLanguage.japanese);
    expect(sentOptions?.source, SourceLanguage.automatic);
  });

  for (final size in const [Size(1280, 800), Size(360, 464)]) {
    testWidgets('the last added language can be chosen at $size', (
      tester,
    ) async {
      // 원본 언어가 9개로 늘어도 작은 창에서 끝까지 고를 수 있다 (#128)
      await pumpApp(tester, size: size);
      await tester.tap(find.text('설정'));
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey('settings-source'));
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      await tester.tap(field);
      await tester.pumpAndSettle();
      // 작은 창에서는 메뉴가 화면보다 길어 스크롤해야 보인다
      final last = find.text('포르투갈어', skipOffstage: false).last;
      await tester.ensureVisible(last);
      await tester.pumpAndSettle();
      await tester.tap(last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('적용'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('적용'));
      await tester.pumpAndSettle();
      await start(tester);
      expect(sentOptions?.source, SourceLanguage.portuguese);
    });
  }

  for (final size in const [Size(1280, 800), Size(360, 464)]) {
    testWidgets('translates into Japanese at $size', (tester) async {
      await pumpApp(tester, size: size);
      await tester.tap(find.text('설정'));
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey('settings-target'));
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.tap(find.text('일본어').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('적용'));
      await tester.pumpAndSettle();
      await start(tester);
      expect(find.textContaining('→ 일본어'), findsOneWidget);
      expect(find.textContaining('→ 한국어'), findsNothing);
      expect(sentOptions?.target, TargetLanguage.japanese);
      expect(tester.takeException(), isNull);
    });

    testWidgets('translates a whole monitor at $size', (tester) async {
      await pumpApp(tester, size: size);
      await tester.tap(find.text('번역 시작'));
      await tester.pumpAndSettle();
      // The device name of Windows is replaced by a readable one.
      expect(find.text('Monitor', skipOffstage: false), findsNothing);
      final monitor = find.text('모니터 1', skipOffstage: false);
      await tester.ensureVisible(monitor);
      await tester.pumpAndSettle();
      expect(find.textContaining('메신저'), findsNothing);
      await tester.tap(monitor);
      await tester.pumpAndSettle();
      expect(find.textContaining('메신저', skipOffstage: false), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('target-start')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('동의하고 계속'));
      await tester.pumpAndSettle();
      expect(
        calls.firstWhere((c) => c.method == 'overlay.attachMonitor').arguments,
        7,
      );
      expect(methods(), contains('overlay.setFrame'));
      expect(find.textContaining('모니터 1', skipOffstage: false), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('explains that this Windows cannot capture a monitor', (
    tester,
  ) async {
    await pumpApp(tester);
    errors['capture.start'] = 'capture_exclusion_failed';
    await start(tester);
    expect(find.text('모니터 전체는 번역할 수 없어요'), findsWidgets);
  });

  testWidgets('original view removes translations from the preview', (
    tester,
  ) async {
    await pumpApp(tester);
    await start(tester);
    final translated = find.descendant(
      of: find.byType(CapturePreview),
      matching: find.text('게임 시작'),
    );
    expect(translated, findsOneWidget);
    await tester.tap(find.bySemanticsLabel('원본 보기').last);
    await tester.pumpAndSettle();
    expect(translated, findsNothing);
  });

  testWidgets('a closed window is explained and can be replaced', (
    tester,
  ) async {
    await pumpApp(tester);
    await start(tester);
    errors['capture.readFrame'] = 'capture_target_closed';
    await tester.pump(tick);
    await tester.pumpAndSettle();
    final action = find.byKey(const ValueKey('status-action'));
    expect(action, findsOneWidget);
    expect(find.text('선택 전'), findsOneWidget);
    expect(methods(), containsAll(['capture.stop', 'overlay.detach']));

    errors.clear();
    targets = [target('window', 43, 'Movie')];
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.text('Game'), findsNothing);
    await pick(tester, 'Movie');
    // Consent is asked once per run.
    expect(find.text('번역 중'), findsOneWidget);
    expect(
      calls.lastWhere((c) => c.method == 'overlay.attach').arguments,
      '43',
    );
  });

  for (final (error, title) in const [
    (
      ApiException(code: ApiErrorCode.notConfigured, message: ''),
      '서버 주소가 설정되지 않았어요',
    ),
    (
      ApiException(code: 'INVALID_IMAGE', message: '', statusCode: 400),
      '번역하지 못했어요',
    ),
  ]) {
    testWidgets('explains the server error ${error.code}', (tester) async {
      await pumpApp(tester);
      serverError = error;
      await start(tester);
      expect(find.text(title), findsNWidgets(2));
      expect(find.text('연결 오류'), findsOneWidget);
    });
  }

  Future<void> dragRegion(WidgetTester tester) async {
    final canvas = tester.getRect(find.byKey(const ValueKey('region-canvas')));
    expect(canvas.width / canvas.height, moreOrLessEquals(1280 / 720));
    await tester.dragFrom(
      canvas.topLeft + Offset(canvas.width / 4, canvas.height / 4),
      Offset(canvas.width / 2, canvas.height / 2),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('적용'));
    await tester.pumpAndSettle();
  }

  Map<Object?, Object?>? lastRegion() =>
      (calls.lastWhere((c) => c.method == 'capture.readFrame').arguments
              as Map)['region']
          as Map<Object?, Object?>?;

  testWidgets('translates a region dragged on the real window', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('선택 영역 번역'));
    await tester.pumpAndSettle();
    await pick(tester, 'Game');
    await tester.tap(find.text('동의하고 계속'));
    await tester.pumpAndSettle();
    expect(requests, 0);
    await dragRegion(tester);
    expect(find.text('번역 중'), findsOneWidget);
    final region = lastRegion()!;
    expect(region['x'], closeTo(320, 30));
    expect(region['y'], closeTo(180, 30));
    expect(region['width'], closeTo(640, 40));
    expect(region['height'], closeTo(360, 40));
  });

  testWidgets('a new region restarts a running translation', (tester) async {
    await pumpApp(tester);
    await start(tester);
    expect(lastRegion(), isNull);
    await tester.tap(find.text('선택 영역 번역'));
    await tester.pumpAndSettle();
    expect(methods().where((m) => m == 'capture.start'), hasLength(1));
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(find.text('번역 중'), findsOneWidget);
    expect(methods(), isNot(contains('capture.stop')));

    await tester.tap(find.text('선택 영역 번역'));
    await tester.pumpAndSettle();
    await dragRegion(tester);
    expect(find.text('번역 중'), findsOneWidget);
    expect(methods().where((m) => m == 'capture.start'), hasLength(2));
    expect(lastRegion(), isNotNull);
  });

  testWidgets('a window closed during region selection shows one card', (
    tester,
  ) async {
    await pumpApp(tester);
    await start(tester);
    await tester.tap(find.text('선택 영역 번역'));
    await tester.pumpAndSettle();
    errors['capture.readFrame'] = 'capture_target_closed';
    await tester.pump(tick);
    await tester.pump(tick);
    await tester.pumpAndSettle();
    expect(find.text('번역 영역 선택'), findsNothing);
    expect(find.byKey(const ValueKey('status-action')), findsOneWidget);
  });

  for (final size in [const Size(1280, 800), const Size(360, 640)]) {
    testWidgets('a minimized window is explained at $size', (tester) async {
      await pumpApp(tester, size: size);
      await start(tester);
      Object? synced() =>
          (calls.lastWhere((c) => c.method == 'controlWindow.sync').arguments
              as Map)['minimized'];
      expect(find.text('대상 창이 최소화됐어요'), findsNothing);
      expect(synced(), false);

      minimized = true;
      await tester.pump(tick);
      await tester.pump();
      expect(find.text('대상 창이 최소화됐어요'), findsOneWidget);
      expect(find.textContaining('표시 대기'), findsOneWidget);
      expect(find.textContaining('번역 중'), findsNothing);
      expect(synced(), true);

      minimized = false;
      await tester.pump(tick);
      await tester.pump();
      expect(find.text('대상 창이 최소화됐어요'), findsNothing);
      expect(find.textContaining('번역 중'), findsOneWidget);
      expect(synced(), false);

      minimized = true;
      await tester.pump(tick);
      await tester.pump();
      await tester.tap(find.text(size.width >= 850 ? '종료' : '번역 종료'));
      await tester.pumpAndSettle();
      expect(find.text('대상 창이 최소화됐어요'), findsNothing);
      calls.clear();
      await tester.pump(tick);
      expect(methods(), isNot(contains('overlay.getStatus')));
    });
  }

  for (final size in [const Size(1280, 800), const Size(360, 640)]) {
    testWidgets('an unsupported screen is explained at $size', (tester) async {
      await pumpApp(tester, size: size);
      await start(tester);
      Object? synced() =>
          (calls.lastWhere((c) => c.method == 'controlWindow.sync').arguments
              as Map)['unsupported'];
      const fullscreen = '전체 화면에서는 번역이 안 보일 수 있어요';
      const blackScreen = '화면이 계속 검게 보여요';
      expect(synced(), isNull);

      // Leaving the full screen minimizes the game; the reason stays.
      exclusiveFullscreen = minimized = true;
      await tester.pump(tick);
      await tester.pump();
      expect(find.text(fullscreen), findsOneWidget);
      expect(find.text('대상 창이 최소화됐어요'), findsNothing);
      expect(find.textContaining('표시 대기'), findsOneWidget);
      expect(synced(), 'exclusiveFullscreen');

      exclusiveFullscreen = minimized = false;
      black = true;
      await tester.pump(tick);
      await tester.pump();
      expect(find.text(fullscreen), findsNothing);
      expect(find.text(blackScreen), findsNothing);
      expect(synced(), isNull);
      for (var i = 0; i < 8; i++) {
        await tester.pump(tick);
      }
      expect(find.text(blackScreen), findsOneWidget);
      expect(synced(), 'black');

      black = false;
      await tester.pump(tick);
      await tester.pump();
      expect(find.text(blackScreen), findsNothing);
      expect(find.textContaining('번역 중'), findsOneWidget);
      expect(synced(), isNull);
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in [const Size(1280, 800), const Size(360, 640)]) {
    testWidgets('a repeated request is explained at $size', (tester) async {
      await pumpApp(tester, size: size);
      serverError = const ApiException(
        code: 'TIMEOUT',
        message: 'timeout',
        statusCode: 504,
      );
      await start(tester);
      Object? synced() =>
          (calls.lastWhere((c) => c.method == 'controlWindow.sync').arguments
              as Map)['retrying'];
      expect(find.text('번역을 다시 요청하고 있어요'), findsOneWidget);
      expect(find.textContaining('재시도 중'), findsWidgets);
      expect(find.textContaining('번역 중'), findsNothing);
      expect(synced(), true);

      serverError = null;
      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      expect(find.text('번역을 다시 요청하고 있어요'), findsNothing);
      expect(find.textContaining('번역 중'), findsOneWidget);
      expect(synced(), false);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a narrow window keeps the broadcast and its stop button', (
    tester,
  ) async {
    const streamKey = ValueKey('broadcast-key');
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('nav-broadcast')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(streamKey), 'abc');
    for (final width in [800.0, 600.0, 400.0, 1280.0]) {
      tester.view.physicalSize = Size(width, 700);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byKey(streamKey)).controller!.text,
        'abc',
      );
      expect(tester.takeException(), isNull);
    }

    final source = find.byKey(const ValueKey('broadcast-source'));
    await tester.ensureVisible(source);
    await tester.tap(source);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Game').last);
    await tester.pumpAndSettle();
    stream = {
      'state': 'live',
      'fps': 30.0,
      'bitrateKbps': 6000.0,
      'droppedFrames': 0,
      'reconnects': 0,
      'sound': true,
      'microphone': false,
      'minimized': false,
    };
    final primary = find.byKey(const ValueKey('broadcast-primary'));
    await tester.ensureVisible(primary);
    await tester.tap(primary);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    // The other pages keep the sidebar, which leads back to the broadcast.
    for (final section in ['personal', 'home', 'broadcast']) {
      await tester.tap(find.byKey(ValueKey('nav-$section')));
      for (final width in [800.0, 600.0, 400.0]) {
        tester.view.physicalSize = Size(width, 700);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const ValueKey('nav-broadcast')), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$section $width');
      }
    }
    await tester.ensureVisible(find.text('방송 중지'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('방송 중지'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(methods(), contains('stream.stop'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a window that forbids capture is explained before it starts', (
    tester,
  ) async {
    await pumpApp(tester);
    errors['capture.start'] = 'capture_target_protected';
    await start(tester);
    expect(find.text('이 창은 현재 지원하지 않아요'), findsWidgets);
    expect(requests, 0);
    expect(methods(), isNot(contains('overlay.start')));
  });

  group('settings and history', () {
    late Directory directory;
    setUp(() => directory = Directory.systemTemp.createTempSync('albino_app_'));
    tearDown(() => directory.deleteSync(recursive: true));

    File file(String name) => File('${directory.path}/$name');

    /// Files are written outside the fake clock of widget tests.
    Future<void> settle(WidgetTester tester) async {
      // Every file step continues on the fake clock, so both take turns.
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    /// Waits for the file itself, because Windows can keep a file that was
    /// just replaced locked for a moment.
    Future<void> until(WidgetTester tester, bool Function() done) async {
      for (var i = 0; i < 500; i++) {
        try {
          if (done()) {
            await tester.pumpAndSettle();
            return;
          }
        } on FileSystemException {
          // Not written yet, or still locked.
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      fail('The file did not reach the expected state.');
    }

    Future<void> untilSaved(WidgetTester tester, String value) => until(
      tester,
      () => file('settings.json').readAsStringSync().contains(value),
    );

    Future<void> openSettings(WidgetTester tester) async {
      await tester.tap(find.text('설정'));
      await tester.pumpAndSettle();
    }

    Future<void> turnOnHistory(WidgetTester tester) async {
      await openSettings(tester);
      final toggle = find.byKey(const ValueKey('settings-save-history'));
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(toggle).value, isFalse);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.text('적용'));
      await untilSaved(tester, '"saveHistory":true');
    }

    testWidgets('chosen settings are kept for the next run', (tester) async {
      await pumpApp(tester, dataDirectory: directory);
      expect(find.text('자동 감지 → 한국어'), findsOneWidget);
      await tester.tap(find.text('둘 다'));
      await untilSaved(tester, '"mode":"both"');
      await openSettings(tester);
      await tester.tap(find.byKey(const ValueKey('settings-source')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('영어').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('settings-field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('게임').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('적용'));
      await untilSaved(tester, '"translationField":"game"');

      final saved = await tester.runAsync(SettingsStore(directory).load);
      expect(saved!.source, SourceLanguage.english);
      expect(saved.mode, TranslationMode.both);
      expect(saved.field, TranslationField.game);
      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester, initialSettings: saved, dataDirectory: directory);
      expect(find.text('영어 → 한국어'), findsOneWidget);
      await start(tester);
      expect(sentOptions?.source, SourceLanguage.english);
      expect(sentOptions?.field, TranslationField.game);
    });

    testWidgets('chosen colors reach the overlay and the next run', (
      tester,
    ) async {
      List<Object?> sent() => [
        for (final call in calls)
          if (call.method == 'overlay.setColors') call.arguments,
      ];
      const red = {
        'textColor': 0xff0000,
        'backgroundColor': 0x171b27,
        'backgroundOpacity': 1.0,
      };
      await pumpApp(tester, dataDirectory: directory);
      expect(sent(), isEmpty);

      Future<void> apply() async {
        // The same values are saved again, so an earlier file would look like
        // the new one while that is still being written.
        await until(tester, () {
          if (file('settings.json').existsSync()) {
            file('settings.json').deleteSync();
          }
          return true;
        });
        await openSettings(tester);
        await tester.enterText(
          find.byKey(const ValueKey('settings-text-color')),
          '#FF0000',
        );
        await tester.pump();
        await tester.tap(find.text('적용'));
        await tester.pump();
        await untilSaved(tester, '"textColor":16711680');
      }

      errors['overlay.setColors'] = 'overlay_style_failed';
      await apply();
      expect(sent(), [red]);
      expect(find.textContaining('색상을 적용하지 못했어요'), findsOneWidget);
      errors.clear();
      // The same choice is sent again after a failure, but not after that.
      await apply();
      await apply();
      expect(sent(), [red, red]);

      final saved = await tester.runAsync(SettingsStore(directory).load);
      calls.clear();
      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester, initialSettings: saved!, dataDirectory: directory);
      expect(sent(), [red]);
    });

    testWidgets('a moved translation stays there in the next run', (
      tester,
    ) async {
      List<Object?> sent() => [
        for (final call in calls)
          if (call.method == 'overlay.setOffset') call.arguments,
      ];
      Future<void> command(String name) async {
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall('control.command', name),
          ),
          null,
        );
        await tester.pump();
      }

      await pumpApp(tester, dataDirectory: directory);
      await start(tester);
      expect(sent(), isEmpty);
      await command('moveRight');
      await command('moveUp');
      errors['overlay.setOffset'] = 'invalid_offset';
      await command('moveUp');
      await tester.pump();
      expect(sent(), [
        {'x': 0.01, 'y': 0.0},
        {'x': 0.01, 'y': -0.01},
        {'x': 0.01, 'y': -0.02},
      ]);
      expect(find.textContaining('위치를 옮기지 못했어요'), findsOneWidget);
      await untilSaved(tester, '"overlayOffset":{"x":1,"y":-2}');

      final saved = await tester.runAsync(SettingsStore(directory).load);
      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester, initialSettings: saved!, dataDirectory: directory);
      expect(sent(), [
        {'x': 0.01, 'y': -0.02},
      ]);
    });

    testWidgets('registered terms are used from the next translation', (
      tester,
    ) async {
      await pumpApp(tester, dataDirectory: directory);
      await openSettings(tester);
      final open = find.text('용어 사전 열기');
      await tester.ensureVisible(open);
      await tester.pumpAndSettle();
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(find.text('등록한 용어가 없어요.'), findsOneWidget);

      Future<void> enter(String source, String target) async {
        await tester.enterText(
          find.byKey(const ValueKey('glossary-source')),
          source,
        );
        await tester.enterText(
          find.byKey(const ValueKey('glossary-target')),
          target,
        );
        await tester.tap(find.text('저장'));
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('용어 추가'));
      await tester.pumpAndSettle();
      await enter('Captain', '');
      expect(find.text('원문과 번역을 모두 입력해 주세요.'), findsOneWidget);
      await enter('Captain', '대장');
      await tester.tap(find.byTooltip('Captain 수정'));
      await tester.pumpAndSettle();
      await enter('Captain', '선장');
      expect(find.text('선장'), findsOneWidget);
      await until(
        tester,
        () => file('glossary.json').readAsStringSync().contains('선장'),
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('돌아가기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      await start(tester);
      expect(sentOptions!.glossary.single.toJson(), {
        'source': 'Captain',
        'target': '선장',
      });
    });

    testWidgets('sentences are not kept unless the user agrees', (
      tester,
    ) async {
      await pumpApp(tester, dataDirectory: directory);
      await start(tester);
      expect(find.text('게임 시작'), findsWidgets);
      await settle(tester);
      expect(file('history.json').existsSync(), isFalse);
    });

    testWidgets('agreed sentences can be viewed and deleted', (tester) async {
      await pumpApp(tester, dataDirectory: directory);
      await turnOnHistory(tester);
      await start(tester);
      late List<Object?> entries;
      await until(tester, () {
        entries =
            jsonDecode(file('history.json').readAsStringSync())
                as List<Object?>;
        return true;
      });
      final entry = entries.single! as Map;
      // No image is kept, only the sentence and its time.
      expect(entry.keys, ['text', 'translatedText', 'translatedAt']);
      expect(entry['translatedText'], '게임 시작');

      await tester.tap(find.text('종료'));
      await tester.pumpAndSettle();
      await openSettings(tester);
      await tester.ensureVisible(find.text('번역 기록 보기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('번역 기록 보기'));
      await tester.pumpAndSettle();
      expect(find.text('게임 시작'), findsOneWidget);
      await tester.tap(find.text('모두 삭제'));
      await until(tester, () => !file('history.json').existsSync());
      expect(find.text('저장한 번역이 없어요.'), findsOneWidget);
      await tester.tap(find.text('돌아가기'));
      await tester.pumpAndSettle();
      expect(find.text('오버레이 설정'), findsOneWidget);
    });
  });

  Future<void> press(WidgetTester tester, String command) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('control.command', command),
      ),
      null,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shortcuts control a translation and end with it', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(methods(), isNot(contains('hotkey.register')));
    await start(tester);
    expect(methods().where((m) => m == 'hotkey.register'), hasLength(1));
    await press(tester, 'pauseToggle');
    expect(find.text('일시정지'), findsOneWidget);
    expect(find.text('재개'), findsOneWidget);
    await press(tester, 'pauseToggle');
    await press(tester, 'visibility');
    expect(find.text('번역 숨김'), findsOneWidget);
    await press(tester, 'visibility');
    expect(find.text('번역 중'), findsOneWidget);
    expect(methods(), isNot(contains('hotkey.unregister')));
    await press(tester, 'stop');
    expect(find.text('대기 중'), findsOneWidget);
    expect(methods().where((m) => m == 'hotkey.register'), hasLength(1));
    expect(methods().where((m) => m == 'hotkey.unregister'), hasLength(1));
  });

  testWidgets('a shortcut conflict is explained once', (tester) async {
    await pumpApp(tester);
    errors['hotkey.register'] = 'hotkey_registration_failed';
    await start(tester);
    await tester.pump(tick);
    await tester.pump(tick);
    expect(find.textContaining('단축키를 켜지 못했어요'), findsOneWidget);
    expect(methods().where((m) => m == 'hotkey.register'), hasLength(1));
    await tester.tap(find.text('종료'));
    await tester.pumpAndSettle();
    expect(find.textContaining('단축키를 켜지 못했어요'), findsNothing);
  });

  group('sound', () {
    const sizes = [Size(1280, 800), Size(360, 464)];
    const hello = Caption(text: 'Hello', translatedText: '안녕', isFinal: true);
    const next = Caption(text: 'Hi', translatedText: '반가워', isFinal: true);
    final audioCalls = ['audio.start', 'audio.read', 'audio.stop'];

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    /// Ends the read loop, whose timer would outlive the test.
    Future<void> stop(WidgetTester tester, Size size) async {
      await tap(tester, find.text(size.width >= 850 ? '종료' : '번역 종료'));
      await tester.pump(tick);
    }

    for (final size in sizes) {
      testWidgets('captions run without a window at $size', (tester) async {
        await pumpApp(tester, size: size);
        expect(find.textContaining('음성으로 듣기'), findsOneWidget);
        await tap(tester, find.text('영상 자막'));
        expect(find.textContaining('음성으로 듣기'), findsNothing);
        await tap(tester, find.text('번역 시작'));
        expect(find.text('번역하려면 소리를 서버로 보내야 해요'), findsOneWidget);
        expect(audio, isEmpty);
        await tap(tester, find.text('나중에'));
        await tester.pump(tick);
        expect(methods(), isEmpty);
        expect(audio, isEmpty);

        await tap(tester, find.text('번역 시작'));
        await tap(tester, find.text('동의하고 계속'));
        expect(methods(), contains('audio.start'));
        expect(methods(), isNot(contains('capture.start')));
        expect(methods(), isNot(contains('overlay.show')));
        expect(find.text('소리를 듣고 있어요.'), findsOneWidget);
        expect(find.text('PC 소리'), findsOneWidget);
        expect(find.text('번역 결과는 원문 위치에 표시돼요.'), findsNothing);
        expect(find.textContaining('번역 중'), findsOneWidget);
        await press(tester, 'visibility');
        await press(tester, 'original');
        expect(find.text('번역 숨김'), findsNothing);
        expect(methods(), isNot(contains('overlay.show')));
        expect(find.textContaining('영상 위 자막을 숨겼어요'), findsOneWidget);
        audio.single.add(hello);
        await tester.pumpAndSettle();
        expect(find.text('안녕'), findsOneWidget);
        expect(methods(), isNot(contains('caption.show')));
        await press(tester, 'visibility');
        expect(find.textContaining('영상 위 자막을 숨겼어요'), findsNothing);
        audio.single.add(next);
        await tester.pumpAndSettle();
        expect(calls.lastWhere((c) => c.method == 'caption.show').arguments, {
          'text': '반가워',
        });
        expect(tester.takeException(), isNull);

        await tap(tester, find.text('일시정지').last);
        await tester.pump(tick);
        expect(methods(), contains('audio.stop'));
        calls.clear();
        await tester.pump(tick);
        expect(methods().where(audioCalls.contains), isEmpty);
        await tap(tester, find.text('재개'));
        expect(audio, hasLength(2));
        await stop(tester, size);
        calls.clear();
        await tester.pump(tick);
        expect(methods().where(audioCalls.contains), isEmpty);
        expect(requests, 0);
      });

      testWidgets('a sound failure keeps the screen going at $size', (
        tester,
      ) async {
        await pumpApp(tester, size: size);
        audioError = const ApiException(
          code: ApiErrorCode.notConfigured,
          message: '',
        );
        await tap(tester, find.text('둘 다'));
        await tap(tester, find.text('번역 시작'));
        await pick(tester, 'Game');
        expect(find.text('번역하려면 화면과 소리를 서버로 보내야 해요'), findsOneWidget);
        await tap(tester, find.text('동의하고 계속'));
        final retry = find.text('자막 다시 시도');
        expect(retry, findsOneWidget);
        expect(find.textContaining('번역 중'), findsOneWidget);
        expect(find.text('게임 시작', skipOffstage: false), findsWidgets);
        expect(find.byKey(const ValueKey('status-action')), findsNothing);

        audioError = null;
        await tap(tester, retry);
        expect(retry, findsNothing);
        expect(audio, hasLength(1));
        await stop(tester, size);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('dual captions appear over the chosen window', (tester) async {
      await pumpApp(
        tester,
        initialSettings: const AppSettings(mode: TranslationMode.both),
      );
      await tap(tester, find.text('설정'));
      await tap(tester, find.byKey(const ValueKey('settings-dual-captions')));
      await tap(tester, find.text('적용'));
      await start(tester);
      audio.single.add(hello);
      await tester.pumpAndSettle();
      expect(calls.lastWhere((c) => c.method == 'caption.show').arguments, {
        'text': '안녕',
        'original': 'Hello',
        'targetHandle': 42,
      });

      // One shortcut hides the translated text and the captions together.
      await press(tester, 'visibility');
      expect(methods(), contains('caption.hide'));
      expect(find.text('번역 숨김'), findsOneWidget);
      await stop(tester, const Size(1280, 800));
    });

    testWidgets('screen consent does not cover sound', (tester) async {
      await pumpApp(tester);
      await start(tester);
      expect(audio, isEmpty);
      await tap(tester, find.text('종료'));
      await tap(tester, find.text('영상 자막'));
      await tap(tester, find.text('번역 시작'));
      expect(find.text('번역하려면 소리를 서버로 보내야 해요'), findsOneWidget);
      expect(audio, isEmpty);
    });

    testWidgets('pausing a failed caption does not listen again', (
      tester,
    ) async {
      await pumpApp(
        tester,
        initialSettings: const AppSettings(mode: TranslationMode.audio),
      );
      audioError = const ApiException(
        code: ApiErrorCode.notConfigured,
        message: '',
      );
      await tap(tester, find.text('번역 시작'));
      await tap(tester, find.text('동의하고 계속'));
      expect(find.text('자막 오류'), findsOneWidget);
      expect(find.text('번역 중'), findsNothing);
      await tap(tester, find.text('일시정지'));
      expect(find.text('자막 다시 시도'), findsNothing);
      audioError = null;
      await tap(tester, find.text('재개'));
      expect(audio, hasLength(1));
      await stop(tester, const Size(1280, 800));
    });
  });

  testWidgets('a missing macOS permission says where to allow it', (
    tester,
  ) async {
    await pumpApp(tester);
    errors['capture.listTargets'] = 'capture_access_denied';
    await tester.tap(find.text('번역 시작'));
    await tester.pumpAndSettle();
    expect(find.text('화면 녹화를 허용해 주세요'), findsOneWidget);
    expect(find.textContaining('화면 및 시스템 오디오 녹음'), findsOneWidget);
    errors.clear();
    await tester.tap(find.text('목록 새로고침'));
    await tester.pumpAndSettle();
    expect(find.text('Game'), findsOneWidget);
  });

  testWidgets('a failed window list can be loaded again', (tester) async {
    await pumpApp(tester);
    errors['capture.listTargets'] = 'capture_failed';
    await tester.tap(find.text('번역 시작'));
    await tester.pumpAndSettle();
    expect(find.text('창 목록을 불러오지 못했어요'), findsOneWidget);
    errors.clear();
    await tester.tap(find.text('목록 새로고침'));
    await tester.pumpAndSettle();
    expect(find.text('Game'), findsOneWidget);
  });
}
