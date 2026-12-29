import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/features/glossary/domain/glossary_term.dart';
import 'package:albino_client/features/translation/data/screen_translation_api.dart';
import 'package:albino_client/features/translation/domain/screen_translation.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer server;
  late ScreenTranslationApi api;

  ScreenTranslationApi createApi(Duration timeout) => ScreenTranslationApi(
    baseUrl: Uri.parse('http://127.0.0.1:${server.port}/'),
    timeout: timeout,
  );

  void handle(Future<void> Function(HttpRequest request) handler) {
    server.listen((request) async {
      await handler(request);
      await request.response.close();
    });
  }

  Future<ScreenTranslation> translate({
    TranslationOptions options = const TranslationOptions(),
  }) => api.translate(
    frameId: 'f-7',
    sessionId: 'session-1',
    jpegBytes: Uint8List.fromList([0xFF, 0xD8, 0x0D, 0x0A, 0xFF, 0xD9]),
    options: options,
  );

  Matcher throwsApi(String code, {required bool retryable}) => throwsA(
    isA<ApiException>()
        .having((error) => error.code, 'code', code)
        .having((error) => error.isRetryable, 'isRetryable', retryable),
  );

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    api = createApi(const Duration(milliseconds: 500));
  });

  tearDown(() async {
    api.close();
    await server.close(force: true);
  });

  test('sends the frame as multipart and decodes the result', () async {
    late String path;
    late String body;
    handle((request) async {
      path = request.uri.path;
      body = latin1.decode(
        await request.fold<List<int>>([], (all, chunk) => all..addAll(chunk)),
      );
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'frameId': 'f-7',
          'skipped': false,
          'imageWidth': 1280,
          'imageHeight': 720,
          'blocks': [
            {
              'id': 'b1',
              'text': 'ITEM SHOP',
              'translatedText': '아이템 상점',
              'confidence': 1,
              'bbox': {'x': 10, 'y': 20, 'width': 300, 'height': 40},
              'changed': true,
              'cached': true,
              'language': 'en',
              'polygon': [
                [10, 20],
                [310, 20],
                [310, 60],
                [10, 60],
              ],
              'angle': 0.0,
            },
            {
              'id': 'b2',
              'text': 'Quest',
              'translatedText': null,
              'confidence': 0.61,
              'bbox': {'x': 0, 'y': 0, 'width': 5, 'height': 5},
              'error': 'TIMEOUT',
              'polygon': [
                [0, 0],
                [0, 50],
                [-20, 50],
                [-20, 0],
              ],
              'angle': 90,
            },
          ],
        }),
      );
    });

    final result = await translate(
      options: const TranslationOptions(field: TranslationField.game),
    );

    expect(path, '/api/v1/screen-translations');
    expect(body, contains('name="frameId"\r\n\r\nf-7\r\n'));
    expect(body, contains('name="sessionId"\r\n\r\nsession-1\r\n'));
    expect(body, contains('name="sourceLanguage"\r\n\r\nen\r\n'));
    expect(body, contains('name="targetLanguage"\r\n\r\nko\r\n'));
    expect(body, contains('name="mode"\r\n\r\ngame\r\n'));
    expect(body, isNot(contains('name="glossary"')));
    expect(
      body,
      contains(
        'Content-Type: image/jpeg\r\n\r\n\xFF\xD8\r\n\xFF\xD9\r\n--albino-',
      ),
    );
    expect(result.frameId, 'f-7');
    expect(result.blocks.first.translatedText, '아이템 상점');
    expect(result.blocks.first.cached, isTrue);
    expect(
      result.blocks.first.box,
      const TextBox(x: 10, y: 20, width: 300, height: 40),
    );
    expect(result.blocks.last.translatedText, isNull);
    expect(result.blocks.first.tilt, isNull);
    expect(result.blocks.last.tilt?.angle, 90);
    expect(result.blocks.first.failed, isFalse);
    expect(result.blocks.last.failed, isTrue);
  });

  test('does not count an unsupported language as a failure', () {
    RecognizedText block(String? error) => RecognizedText.fromJson({
      'text': 'สวัสดี',
      'translatedText': null,
      'confidence': 0.9,
      'bbox': {'x': 0, 'y': 0, 'width': 5, 'height': 5},
      'language': 'th',
      'error': error,
    });
    expect(block('UNSUPPORTED_LANGUAGE').failed, isFalse);
    expect(block('UNSUPPORTED_LANGUAGE').translatedText, isNull);
    expect(block('PROVIDER_UNAVAILABLE').failed, isTrue);
  });

  test('sends the access token without following redirects', () async {
    final tokens = <String?>[];
    handle((request) async {
      tokens.add(request.headers.value('X-App-Token'));
      if (tokens.length == 1) return;
      request.response.statusCode = 302;
      request.response.headers.set('location', '/elsewhere');
    });
    String? token;
    final api = ScreenTranslationApi(
      baseUrl: Uri.parse('http://127.0.0.1:${server.port}/'),
      readToken: () => token,
    );
    addTearDown(api.close);
    await api.deleteSession('session-1');
    token = 'secret';
    await expectLater(
      api.checkHealth(),
      throwsApi('http_302', retryable: false),
    );
    expect(tokens, [null, 'secret']);
  });

  test('reports a rejected token', () async {
    handle((request) async {
      expect(request.method, 'DELETE');
      request.response.statusCode = 401;
      request.response.write(
        jsonEncode({
          'error': {'code': 'UNAUTHORIZED', 'message': 'missing or invalid'},
        }),
      );
    });
    await expectLater(
      api.checkToken(),
      throwsApi(ApiErrorCode.unauthorized, retryable: false),
    );
  });

  test('sends the glossary as JSON', () async {
    late String body;
    handle((request) async {
      body = utf8.decode(
        await request.fold<List<int>>([], (all, chunk) => all..addAll(chunk)),
        allowMalformed: true,
      );
      request.response.write(jsonEncode({'frameId': 'f-7', 'blocks': []}));
    });
    await translate(
      options: const TranslationOptions(
        glossary: [GlossaryTerm(source: 'The "Captain"', target: '대장')],
      ),
    );
    expect(
      body,
      contains(
        'name="glossary"\r\n\r\n'
        r'[{"source":"The \"Captain\"","target":"대장"}]'
        '\r\n',
      ),
    );
  });

  test('reads the server state', () async {
    late String request;
    handle((incoming) async {
      request = '${incoming.method} ${incoming.uri.path}';
      incoming.response.write(
        jsonEncode({
          'status': 'degraded',
          'version': '0.1.0',
          'mockMode': false,
          'ocr': {'ready': true, 'engine': 'paddleocr'},
          'translator': {'ready': false, 'provider': 'deepl'},
          'stt': {'ready': false, 'engine': 'disabled'},
        }),
      );
    });
    final health = await api.checkHealth();
    expect(request, 'GET /api/v1/health');
    expect(health.ocrReady, isTrue);
    expect(health.translatorReady, isFalse);
    expect(health.usesExampleData, isFalse);
  });

  test('rejects a health response from another service', () async {
    handle((request) async => request.response.write('{"status": "ok"}'));
    await expectLater(
      api.checkHealth(),
      throwsApi(ApiErrorCode.invalidResponse, retryable: false),
    );
  });

  test('keeps the server error code and retry delay', () async {
    handle((request) async {
      await request.drain<void>();
      request.response.statusCode = 429;
      request.response.headers.set('Retry-After', '7');
      request.response.write(
        jsonEncode({
          'error': {'code': 'RATE_LIMITED', 'message': 'too many requests'},
        }),
      );
    });

    await expectLater(
      translate(),
      throwsA(
        isA<ApiException>()
            .having((error) => error.code, 'code', ApiErrorCode.rateLimited)
            .having(
              (error) => error.retryAfter,
              'retryAfter',
              const Duration(seconds: 7),
            )
            .having((error) => error.isRetryable, 'isRetryable', isTrue),
      ),
    );
  });

  test('does not retry rejected input and accepts non-JSON errors', () async {
    handle((request) async {
      await request.drain<void>();
      request.response.statusCode = 413;
      request.response.write('<html>too large</html>');
    });
    await expectLater(translate(), throwsApi('http_413', retryable: false));
  });

  test('rejects malformed responses without exposing their text', () async {
    handle((request) async {
      await request.drain<void>();
      request.response.write('{"frameId": "f-7", "blocks": ["secret text"]}');
    });
    await expectLater(
      translate(),
      throwsA(
        isA<ApiException>()
            .having((error) => error.code, 'code', ApiErrorCode.invalidResponse)
            .having(
              (error) => error.toString(),
              'toString',
              isNot(contains('secret')),
            ),
      ),
    );
  });

  test('reports a timeout', () async {
    handle((request) async {
      await request.drain<void>();
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await expectLater(
      translate(),
      throwsApi(ApiErrorCode.timeout, retryable: true),
    );
  });

  test('reports an unreachable server', () async {
    // Windows는 연결 거부를 알리는 데 2초쯤 걸려 짧은 제한 시간에 먼저 걸린다.
    api.close();
    api = createApi(const Duration(seconds: 10));
    await server.close(force: true);
    await expectLater(
      translate(),
      throwsApi(ApiErrorCode.network, retryable: true),
    );
  });

  test('deletes the server session', () async {
    late String request;
    handle((incoming) async {
      request = '${incoming.method} ${incoming.uri.path}';
      incoming.response.statusCode = 204;
    });
    await api.deleteSession('session-1');
    expect(request, 'DELETE /api/v1/sessions/session-1');
  });
}
