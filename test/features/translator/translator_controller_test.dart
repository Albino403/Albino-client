import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/overlay/overlay_style.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/settings/domain/app_settings.dart';
import 'package:albino_client/features/settings/domain/translation_mode.dart';
import 'package:albino_client/features/translation/data/server_address.dart';
import 'package:albino_client/features/translation/domain/screen_translation.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:albino_client/features/translator/translator_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

CaptureTarget _window(int handle, String title) => CaptureTarget(
  kind: CaptureTargetKind.window,
  handle: handle,
  title: title,
  bounds: const ScreenRect(x: 0, y: 0, width: 1280, height: 720),
  dpi: 96,
  isPrimary: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(NativeChannel.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<String> calls;
  late Map<String, String> errors;
  late List<(String?, bool)> failures;
  late List<OverlayApplyFailure> applyFailures;
  ApiException? serverError;
  var detected = 'ja';

  setUp(() {
    calls = [];
    errors = {};
    failures = [];
    applyFailures = [];
    serverError = null;
    detected = 'ja';
    var frameId = 0;
    const rect = {'x': 0, 'y': 0, 'width': 1280, 'height': 720};
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (errors[call.method] case final code?) {
        throw PlatformException(code: code);
      }
      return switch (call.method) {
        'capture.readFrame' => {
          'frameId': ++frameId,
          'imageBytes': Uint8List(1),
          'frameWidth': 1280,
          'frameHeight': 720,
          'region': rect,
          'targetHandle': 42,
          'targetBounds': rect,
          'dpi': 96,
          'black': false,
        },
        'overlay.setFrame' => true,
        _ => null,
      };
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  TranslatorController create({AppSettings settings = const AppSettings()}) {
    final controller = TranslatorController(
      onSessionFailed: (code, {required fromServer}) =>
          failures.add((code, fromServer)),
      onApplyFailed: applyFailures.add,
      initialSettings: settings,
      translate:
          ({
            required frameId,
            required sessionId,
            required jpegBytes,
            required options,
          }) async {
            if (serverError case final error?) throw error;
            return ScreenTranslation(
              frameId: frameId,
              skipped: false,
              blocks: [
                RecognizedText(
                  text: 'スタート',
                  translatedText: '게임 시작',
                  confidence: .9,
                  box: const TextBox(x: 10, y: 20, width: 200, height: 40),
                  cached: false,
                  language: detected,
                ),
              ],
            );
          },
    );
    addTearDown(controller.dispose);
    return controller;
  }

  test('choosing the translated language as the original resets it', () {
    final controller = create(
      settings: const AppSettings(target: TargetLanguage.japanese),
    );
    expect(controller.languages, '자동 감지 → 일본어');
    controller.setSource(SourceLanguage.english);
    expect(controller.floating.languages, '영어 → 일본어');
    controller.setSource(SourceLanguage.japanese);
    expect(controller.floating.languages, '일본어 → 한국어');
    controller.setSource(SourceLanguage.korean);
    expect(controller.floating.languages, '한국어 → 일본어');
  });

  test('does not capture without a target or consent', () async {
    final controller = create();
    controller.giveConsent(TranslationMode.screen);
    await controller.start();
    expect(calls, isEmpty);

    final other = create()..chooseTarget(_window(42, 'Game'));
    await other.start();
    expect(
      await other.selectRegion((_) async => fail('must not be asked')),
      isFalse,
    );
    expect(calls, isNot(contains('capture.start')));
    expect(other.active, isFalse);
  });

  test('consent for the screen does not cover sound', () {
    final controller = create()..giveConsent(TranslationMode.screen);
    expect(controller.needsConsent(TranslationMode.screen), isFalse);
    expect(controller.needsConsent(TranslationMode.both), isTrue);
    controller.giveConsent(TranslationMode.audio);
    expect(controller.needsConsent(TranslationMode.both), isFalse);
  });

  test('shows the detected language only while translating', () async {
    final controller = create()
      ..chooseTarget(_window(42, 'Game'))
      ..giveConsent(TranslationMode.screen);
    expect(controller.sourceLabel, '자동 감지');
    await controller.start();
    await pumpEventQueue();
    expect(controller.active, isTrue);
    expect(controller.sourceLabel, '자동 감지 · 일본어');
    expect(controller.shownFrame, isNotNull);

    await controller.session.stop();
    expect(controller.sourceLabel, '자동 감지');
    expect(controller.shownFrame, isNull);
    controller.setSource(SourceLanguage.english);
    expect(controller.sourceLabel, '영어');
    controller.setSource(SourceLanguage.japanese);
    expect(controller.sourceLabel, '일본어');
    controller.setSource(SourceLanguage.french);
    expect(controller.sourceLabel, '프랑스어');
  });

  test('a Latin script screen is shown as English and others', () async {
    // 서버는 프랑스어·독일어 줄도 문자 체계로 판별해 en 으로 보낸다 (#128)
    detected = 'en';
    final controller = create()
      ..chooseTarget(_window(42, 'Game'))
      ..giveConsent(TranslationMode.screen);
    await controller.start();
    await pumpEventQueue();
    expect(controller.sourceLabel, '자동 감지 · 영어 등');
    await controller.session.stop();
  });

  test('reports a failed session once, and again after a retry', () async {
    serverError = const ApiException(
      code: ApiErrorCode.unauthorized,
      message: 'Rejected.',
    );
    final controller = create()
      ..chooseTarget(_window(42, 'Game'))
      ..giveConsent(TranslationMode.screen);
    await controller.start();
    await pumpEventQueue();
    expect(controller.session.state, TranslationState.error);
    expect(controller.failedByServer, isTrue);
    expect(failures, [(ApiErrorCode.unauthorized, true)]);

    await controller.start();
    await pumpEventQueue();
    expect(failures, hasLength(2));
  });

  test('a region belongs to the window it was chosen on', () async {
    final controller = create()
      ..chooseTarget(_window(42, 'Game'))
      ..giveConsent(TranslationMode.screen);
    Future<bool> select(Rect? rect) => controller.selectRegion((read) async {
      await read();
      return rect;
    });

    expect(await select(const Rect.fromLTWH(0, 0, .5, .5)), isTrue);
    expect(
      controller.region,
      const ScreenRect(x: 0, y: 0, width: 640, height: 360),
    );
    expect(controller.targetLabel, 'Game · 640 × 360');
    expect(calls.last, 'capture.stop');

    expect(await select(null), isFalse);
    expect(controller.region, isNotNull);
    controller.chooseTarget(_window(42, 'Game'));
    expect(controller.region, isNotNull);

    // The whole frame is the same as no region.
    expect(await select(const Rect.fromLTWH(0, 0, 1, 1)), isTrue);
    expect(controller.region, isNull);

    await select(const Rect.fromLTWH(0, 0, .5, .5));
    controller.chooseTarget(_window(43, 'Movie'));
    expect(controller.region, isNull);
    expect(controller.selection, isNull);
  });

  test('a capture failure while choosing a region is reported', () async {
    final controller = create()
      ..chooseTarget(_window(42, 'Game'))
      ..giveConsent(TranslationMode.screen);
    errors['capture.start'] = 'capture_target_closed';
    expect(
      await controller.selectRegion((_) async => fail('must not be asked')),
      isFalse,
    );
    expect(failures, [('capture_target_closed', false)]);
  });

  test('rejected colors are reported and applied again later', () async {
    errors['overlay.setColors'] = 'overlay_failed';
    const colors = OverlayColors(opacity: .5);
    final controller = create(settings: const AppSettings(colors: colors));
    await pumpEventQueue();
    expect(applyFailures, [OverlayApplyFailure.colors]);

    errors.clear();
    calls.clear();
    await controller.applySettings(controller.settings);
    expect(calls, ['overlay.setColors']);
    // Unchanged colors are not sent again once they were accepted.
    await controller.applySettings(controller.settings);
    expect(calls, hasLength(1));
  });

  test('disposing during a start ends the capture', () async {
    final controller = TranslatorController(
      onSessionFailed: (_, {required fromServer}) => fail('disposed'),
      onApplyFailed: (_) => fail('disposed'),
    );
    controller
      ..chooseTarget(_window(42, 'Game'))
      ..giveConsent(TranslationMode.screen);
    final started = controller.start();
    controller.dispose();
    await started;
    await pumpEventQueue();
    expect(controller.active, isFalse);
    expect(calls, isNot(contains('controlWindow.show')));
  });

  test('disposing while translating deletes the server session', () async {
    // The test binding answers every HTTP request with 400 by itself.
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = overrides);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final translated = Completer<void>();
    final deleted = Completer<String>();
    server.listen((request) async {
      if (request.method == 'DELETE') {
        deleted.complete(request.uri.path);
        request.response.statusCode = HttpStatus.noContent;
      } else {
        final body = latin1.decode(
          await request.expand((part) => part).toList(),
        );
        final frameId = RegExp(
          r'name="frameId"\r\n\r\n([^\r]*)',
        ).firstMatch(body)!.group(1);
        request.response
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode({'frameId': frameId, 'skipped': false, 'blocks': []}),
          );
      }
      await request.response.close();
      if (request.method != 'DELETE' && !translated.isCompleted) {
        translated.complete();
      }
    });

    final controller =
        TranslatorController(
            onSessionFailed: (_, {required fromServer}) => fail('failed'),
            onApplyFailed: (_) => fail('failed'),
            server: ServerAddress(
              initial: Uri.parse('http://127.0.0.1:${server.port}'),
            ),
          )
          ..chooseTarget(_window(42, 'Game'))
          ..giveConsent(TranslationMode.screen);
    await controller.start();
    await translated.future.timeout(const Duration(seconds: 5));
    controller.dispose();
    expect(
      await deleted.future.timeout(const Duration(seconds: 5)),
      startsWith('/api/v1/sessions/'),
    );
  });
}
