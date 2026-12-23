import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/features/captions/domain/caption.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';

/// 열려 있는 자막 연결. 연결이 끊기면 [captions]가 오류 없이 끝난다.
final class AudioConnection {
  const AudioConnection({
    required this.captions,
    required this.send,
    required this.close,
  });

  final Stream<Caption> captions;
  final void Function(Uint8List pcm) send;
  final Future<void> Function() close;
}

/// 소리를 보내고 인식·번역한 자막을 받는다.
///
/// 소리와 자막은 개인정보가 될 수 있어 로그로 남기지 않는다.
final class AudioStreamApi {
  const AudioStreamApi({
    required Uri baseUrl,
    String? token,
    this.timeout = const Duration(seconds: 5),
  }) : _baseUrl = baseUrl,
       _token = token;

  final Uri _baseUrl;

  /// 서버 접속 토큰. 틀리면 서버가 자막 대신 오류를 보내고 연결을 닫는다.
  final String? _token;
  final Duration timeout;

  Future<AudioConnection> connect(TargetLanguage target) async {
    final url = _baseUrl.replace(
      scheme: _baseUrl.scheme == 'https' ? 'wss' : 'ws',
      pathSegments: [
        ..._baseUrl.pathSegments.where((segment) => segment.isNotEmpty),
        'api',
        'v1',
        'audio-stream',
      ],
    );
    final client = HttpClient();
    final WebSocket socket;
    try {
      socket = await WebSocket.connect(
        '$url',
        headers: {'X-App-Token': ?_token},
        customClient: client,
      ).timeout(timeout);
    } on TimeoutException catch (_, stackTrace) {
      Error.throwWithStackTrace(
        const ApiException(
          code: ApiErrorCode.timeout,
          message: 'The audio stream did not open in time.',
        ),
        stackTrace,
      );
    } on IOException catch (error, stackTrace) {
      Error.throwWithStackTrace(
        ApiException(
          code: ApiErrorCode.network,
          message: 'Cannot open the audio stream (${error.runtimeType}).',
        ),
        stackTrace,
      );
    } finally {
      // 연결된 소켓은 분리되어 있어 영향을 받지 않는다.
      client.close(force: true);
    }

    // 서버가 응답 없이 사라진 경우에도 연결이 끝나게 한다.
    socket.pingInterval = const Duration(seconds: 10);
    socket.add(
      jsonEncode({
        'type': 'start',
        // 서버의 음성 인식은 영어만 지원하며 자동 감지를 받지 않는다.
        'sourceLanguage': SourceLanguage.english.code,
        'targetLanguage': target.code,
        'sampleRate': 16000,
        'channels': 1,
      }),
    );
    return AudioConnection(
      captions: socket
          .map(_decodeMessage)
          .where((caption) => caption != null)
          .cast<Caption>(),
      send: socket.add,
      close: () => socket.close(),
    );
  }

  /// 문장 하나의 오류는 건너뛴다. 번역만 실패했으면 원문 자막이 따로 온다.
  static Caption? _decodeMessage(Object? message) {
    Object? json;
    try {
      json = message is String ? jsonDecode(message) : null;
    } on FormatException {
      // 아래에서 형식 오류로 처리한다.
    }
    return switch (json) {
      {'type': 'partial', 'text': final String text} => Caption(
        text: text,
        translatedText: null,
        isFinal: false,
      ),
      {
        'type': 'final',
        'text': final String text,
        'translatedText': final String? translatedText,
      } =>
        Caption(text: text, translatedText: translatedText, isFinal: true),
      {'type': 'error', 'segmentId': int()} => null,
      {
        'type': 'error',
        'error': {'code': final String code, 'message': final String message},
      } =>
        throw ApiException(code: code, message: message),
      _ => throw const ApiException(
        code: ApiErrorCode.invalidResponse,
        message: 'The server sent an invalid caption message.',
      ),
    };
  }
}
