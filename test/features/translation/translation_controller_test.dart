import 'dart:async';
import 'dart:typed_data';

import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/capture/data/capture_session.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/capture/domain/captured_frame.dart';
import 'package:albino_client/features/translation/domain/screen_translation.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:albino_client/features/translation/presentation/translation_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// 화면에 보이는 글자를 [image] 한 바이트로 흉내 낸다.
class _FakeScreen {
  int frameId = 0;
  int image = 0;
  int windowX = 0;
  int reads = 0;
  bool black = false;
  NativePlatformException? error;

  void show(int newImage) {
    image = newImage;
    frameId++;
  }

  Future<CapturedFrame?> read({
    int afterFrameId = 0,
    ScreenRect? region,
  }) async {
    reads++;
    if (error case final error?) {
      throw error;
    }
    if (frameId <= afterFrameId) {
      return null;
    }
    return CapturedFrame(
      frameId: frameId,
      imageBytes: Uint8List.fromList([image]),
      frameWidth: 1280,
      frameHeight: 720,
      region: region ?? const ScreenRect(x: 0, y: 0, width: 1280, height: 720),
      targetHandle: 42,
      targetBounds: ScreenRect(x: windowX, y: 0, width: 1280, height: 720),
      dpi: 96,
      black: black,
    );
  }
}

class _FakeServer {
  final requests = <String>[];
  final sessionIds = <String>{};
  final deletedSessions = <String>[];
  final errors = <ApiException>[];
  Completer<void>? hold;
  String? translatedText = '번역';
  bool failed = false;

  Future<ScreenTranslation> translate({
    required String frameId,
    required String sessionId,
    required Uint8List jpegBytes,
    required TranslationOptions options,
  }) async {
    requests.add(frameId);
    sessionIds.add(sessionId);
    await hold?.future;
    if (errors.isNotEmpty) {
      throw errors.removeAt(0);
    }
    return ScreenTranslation(
      frameId: frameId,
      skipped: false,
      blocks: [
        RecognizedText(
          text: 'image ${jpegBytes.single}',
          translatedText: translatedText,
          confidence: 0.9,
          box: const TextBox(x: 5, y: 6, width: 70, height: 8),
          cached: false,
          language: 'en',
          failed: failed,
        ),
      ],
    );
  }

  Future<void> deleteSession(String sessionId) async {
    deletedSessions.add(sessionId);
  }
}

void main() {
  const tick = Duration(milliseconds: 700);
  const unavailable = ApiException(
    code: 'PROVIDER_UNAVAILABLE',
    message: 'unavailable',
    statusCode: 503,
  );

  late _FakeScreen screen;
  late _FakeServer server;
  late TranslationController controller;

  setUp(() {
    screen = _FakeScreen()..show(1);
    server = _FakeServer();
    controller = TranslationController(
      readFrame: screen.read,
      translate: server.translate,
      deleteSession: server.deleteSession,
    );
  });

  tearDown(() => controller.dispose());

  // testWidgets의 가짜 시계를 쓰고, 검사가 끝나면 남은 타이머를 정리한다.
  void testController(
    String description,
    Future<void> Function(WidgetTester tester) body,
  ) {
    testWidgets(description, (tester) async {
      await body(tester);
      controller.stop();
      await tester.pump();
    });
  }

  testController('reports a screen that stays black without sending it', (
    tester,
  ) async {
    controller.start();
    await tester.pump();
    expect(controller.result!.items, hasLength(1));
    expect(server.requests, hasLength(1));

    screen
      ..black = true
      ..show(0);
    await tester.pump(tick);
    // The old translation is gone at once, the notice waits.
    expect(controller.result!.items, isEmpty);
    expect(controller.blackScreen, isFalse);

    // A black screen that does not change sends no new frames.
    await tester.pump(const Duration(seconds: 5));
    expect(controller.blackScreen, isTrue);
    expect(controller.status, TranslationStatus.running);
    expect(server.requests, hasLength(1));

    screen
      ..black = false
      ..show(2);
    await tester.pump(tick);
    expect(controller.blackScreen, isFalse);
    expect(controller.result!.items, hasLength(1));
    expect(server.requests, hasLength(2));
  });

  testController('ignores a short black scene and forgets it when paused', (
    tester,
  ) async {
    screen.black = true;
    controller.start();
    await tester.pump(const Duration(seconds: 4));
    screen
      ..black = false
      ..show(2);
    await tester.pump(tick);
    await tester.pump(const Duration(seconds: 5));
    expect(controller.blackScreen, isFalse);

    screen
      ..black = true
      ..show(3);
    await tester.pump(tick);
    controller.pause();
    await tester.pump(const Duration(seconds: 6));
    expect(controller.blackScreen, isFalse);

    controller.resume();
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(controller.blackScreen, isTrue);
  });

  testController('publishes boxes in full frame coordinates', (tester) async {
    controller.start(
      region: const ScreenRect(x: 100, y: 200, width: 300, height: 50),
    );
    await tester.pump();

    final result = controller.result!;
    expect(controller.status, TranslationStatus.running);
    expect(result.frameId, 1);
    expect(
      result.items.single.box,
      const TextBox(x: 105, y: 206, width: 70, height: 8),
    );
    expect(result.captureInfo.targetHandle, 42);
    expect(controller.translatedCount, 1);
    expect(controller.averageLatency, isNotNull);
  });

  testController('requests a translation only when the image changes', (
    tester,
  ) async {
    controller.start();
    await tester.pump();
    await tester.pump(tick);
    expect(server.requests, ['f-1']);

    // 새 프레임이지만 번역 영역의 이미지는 같고 창만 움직인 경우.
    screen
      ..windowX = 300
      ..show(1);
    await tester.pump(tick);
    expect(server.requests, ['f-1']);
    expect(controller.result!.captureInfo.targetBounds.x, 300);

    screen.show(2);
    await tester.pump(tick);
    expect(server.requests, ['f-1', 'f-3']);

    // 전에 본 화면으로 돌아오면 저장해 둔 결과를 쓴다.
    screen.show(1);
    await tester.pump(tick);
    expect(server.requests, ['f-1', 'f-3']);
    expect(controller.result!.items.single.text, 'image 1');
    expect(controller.reusedCount, 1);
  });

  testController('pauses without requests and resumes on the current screen', (
    tester,
  ) async {
    controller.start();
    await tester.pump();

    controller.pause();
    screen.show(2);
    final reads = screen.reads;
    await tester.pump(tick * 5);
    expect(controller.status, TranslationStatus.paused);
    expect(screen.reads, reads);
    expect(server.requests, hasLength(1));
    expect(controller.result, isNotNull);

    controller.resume();
    await tester.pump();
    expect(controller.result!.items.single.text, 'image 2');
  });

  testController('ignores a response that arrives after stopping', (
    tester,
  ) async {
    server.hold = Completer<void>();
    controller.start();
    await tester.pump();
    expect(server.requests, hasLength(1));

    controller.stop();
    await tester.pump();
    expect(server.deletedSessions, isEmpty);

    server.hold!.complete();
    await tester.pump();
    expect(controller.status, TranslationStatus.idle);
    expect(controller.result, isNull);
    expect(server.deletedSessions, server.sessionIds.toList());
  });

  testController('retries a still screen after a temporary error', (
    tester,
  ) async {
    server.errors.add(unavailable);
    controller.start();
    await tester.pump();
    expect(controller.status, TranslationStatus.running);
    expect(controller.result, isNull);

    await tester.pump(const Duration(milliseconds: 500));
    expect(server.requests, hasLength(2));
    expect(controller.result, isNotNull);
  });

  testController('waits as long as the rate limit asks', (tester) async {
    server.errors.add(
      const ApiException(
        code: ApiErrorCode.rateLimited,
        message: 'limited',
        statusCode: 429,
        retryAfter: Duration(seconds: 7),
      ),
    );
    controller.start();
    await tester.pump();
    await tester.pump(const Duration(seconds: 6));
    expect(server.requests, hasLength(1));
    expect(controller.retrying, isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(server.requests, hasLength(2));
    expect(controller.retrying, isFalse);
  });

  testController('stops reporting a retry when it is paused', (tester) async {
    server.errors.add(unavailable);
    controller.start();
    await tester.pump();
    expect(controller.retrying, isTrue);
    controller.pause();
    expect(controller.retrying, isFalse);
    controller.resume();
    await tester.pump();
    expect(controller.retrying, isFalse);
    expect(controller.result, isNotNull);
  });

  testController('fails after limited retries and can be resumed', (
    tester,
  ) async {
    controller.start();
    await tester.pump();
    screen.show(2);
    server.errors.addAll(List.filled(4, unavailable));
    await tester.pump(tick);
    for (final milliseconds in [500, 1000, 2000]) {
      await tester.pump(Duration(milliseconds: milliseconds));
    }

    expect(controller.status, TranslationStatus.failed);
    expect(controller.error, unavailable);
    expect(controller.result, isNull);
    expect(server.requests, hasLength(5));
    await tester.pump(tick * 5);
    expect(server.requests, hasLength(5));

    controller.resume();
    await tester.pump();
    expect(controller.status, TranslationStatus.running);
    expect(controller.error, isNull);
    expect(controller.result, isNotNull);
  });

  testController('stops immediately when the target window closes', (
    tester,
  ) async {
    controller.start();
    await tester.pump();
    screen.error = const NativePlatformException(
      code: CaptureErrorCode.targetClosed,
      message: 'closed',
    );
    await tester.pump(tick);

    expect(controller.status, TranslationStatus.failed);
    expect(controller.error!.code, CaptureErrorCode.targetClosed);
    expect(controller.result, isNull);
  });

  testController('leaves the original text when it was not translated', (
    tester,
  ) async {
    server.translatedText = null;
    controller.start();
    await tester.pump();
    expect(controller.result!.items, isEmpty);
    expect(controller.translatedCount, 0);
    await tester.pump(tick * 20);
    expect(server.requests, hasLength(1));
  });

  testController('asks again for a still screen with a failed sentence', (
    tester,
  ) async {
    server
      ..translatedText = null
      ..failed = true;
    controller.start();
    await tester.pump();
    expect(controller.status, TranslationStatus.running);
    expect(controller.result!.items, isEmpty);
    await tester.pump(tick);
    await tester.pump(tick);
    expect(server.requests, hasLength(1));

    server
      ..translatedText = '번역'
      ..failed = false;
    await tester.pump(tick);
    expect(server.requests, hasLength(2));
    expect(controller.result!.items.single.translatedText, '번역');
    for (var i = 0; i < 20; i++) {
      await tester.pump(tick);
    }
    expect(server.requests, hasLength(2));
  });

  testController('stops asking for a sentence that keeps failing', (
    tester,
  ) async {
    server
      ..translatedText = null
      ..failed = true;
    controller.start();
    await tester.pump();
    for (var i = 0; i < 60; i++) {
      await tester.pump(tick);
    }
    expect(server.requests, hasLength(4));
    expect(controller.status, TranslationStatus.running);
  });
}
