import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/features/captions/data/audio_stream_api.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer server;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  });
  tearDown(() => server.close(force: true));

  Future<AudioConnection> connect({String? token}) async {
    final connection = await AudioStreamApi(
      baseUrl: Uri.parse('http://127.0.0.1:${server.port}/'),
      token: token,
    ).connect(TargetLanguage.korean);
    addTearDown(connection.close);
    return connection;
  }

  /// 연결을 하나 받아 시작 메시지와 소리를 확인한 뒤 [replies]를 보내고 닫는다.
  Future<List<Object?>> serve(List<Object?> replies) async {
    final request = await server.first;
    expect(request.uri.path, '/api/v1/audio-stream');
    final socket = await WebSocketTransformer.upgrade(request);
    final received = await socket.take(2).toList();
    for (final reply in replies) {
      socket.add(jsonEncode(reply));
    }
    await socket.close();
    return received;
  }

  test('sends the access token and reports a rejected one', () async {
    final rejected = server.first.then((request) async {
      final token = request.headers.value('X-App-Token');
      final socket = await WebSocketTransformer.upgrade(request);
      socket.add(
        jsonEncode({
          'type': 'error',
          'error': {'code': 'UNAUTHORIZED', 'message': 'missing or invalid'},
        }),
      );
      await socket.close(1008);
      return token;
    });
    final connection = await connect(token: 'secret');
    await expectLater(
      connection.captions,
      emitsError(
        isA<ApiException>().having(
          (error) => error.code,
          'code',
          ApiErrorCode.unauthorized,
        ),
      ),
    );
    expect(await rejected, 'secret');
  });

  test('sends sound and decodes captions', () async {
    final served = serve([
      {'type': 'partial', 'segmentId': 1, 'text': 'Hel'},
      {
        'type': 'error',
        'segmentId': 1,
        'error': {'code': 'PROVIDER_UNAVAILABLE', 'message': 'failed'},
      },
      {
        'type': 'final',
        'segmentId': 1,
        'text': 'Hello',
        'translatedText': null,
        'startMs': 0,
        'endMs': 900,
      },
      {
        'type': 'final',
        'segmentId': 2,
        'text': 'Bye',
        'translatedText': '잘 가',
        'startMs': 900,
        'endMs': 1500,
      },
    ]);
    final connection = await connect();
    connection.send(Uint8List.fromList([1, 2]));
    final captions = await connection.captions.toList();

    final received = await served;
    expect(jsonDecode(received.first! as String), {
      'type': 'start',
      'sourceLanguage': 'en',
      'targetLanguage': 'ko',
      'sampleRate': 16000,
      'channels': 1,
    });
    expect(received.last, [1, 2]);
    expect(captions.map((c) => (c.text, c.translatedText, c.isFinal)), [
      ('Hel', null, false),
      ('Hello', null, true),
      ('Bye', '잘 가', true),
    ]);
  });

  test('reports a stream level error', () async {
    final served = serve([
      {
        'type': 'error',
        'segmentId': null,
        'error': {'code': 'INVALID_REQUEST', 'message': 'bad start'},
      },
    ]);
    final connection = await connect();
    connection.send(Uint8List(2));
    await expectLater(
      connection.captions.first,
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'INVALID_REQUEST'),
      ),
    );
    await served;
  });

  test('reports a refused upgrade as a network error', () async {
    server.listen((request) {
      request.response.statusCode = HttpStatus.notFound;
      request.response.close();
    });
    await expectLater(
      connect(),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', ApiErrorCode.network),
      ),
    );
  });
}
