import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/features/translation/domain/screen_translation.dart';
import 'package:albino_client/features/translation/domain/server_health.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';

/// 화면 이미지를 보내 문자 인식과 번역 결과를 한 번에 받는다.
///
/// 이미지와 번역문은 개인정보가 될 수 있어 로그로 남기지 않는다.
final class ScreenTranslationApi {
  ScreenTranslationApi({
    required Uri baseUrl,
    HttpClient? httpClient,
    String? Function()? readToken,
    this.timeout = const Duration(seconds: 12),
  }) : _baseUrl = baseUrl,
       _readToken = readToken,
       _httpClient = httpClient ?? HttpClient() {
    _httpClient.connectionTimeout = const Duration(seconds: 3);
  }

  static const _tokenHeader = 'X-App-Token';
  static const _checkTimeout = Duration(seconds: 5);

  final Uri _baseUrl;

  /// 요청을 보내는 서버 주소.
  Uri get baseUrl => _baseUrl;
  final HttpClient _httpClient;

  /// 서버 접속 토큰. 저장한 토큰이 없으면 null을 반환한다.
  final String? Function()? _readToken;

  /// 서버의 문자 인식(5초)과 번역 재시도(약 6.6초)를 합친 최악의 시간보다 길다.
  final Duration timeout;

  Future<ScreenTranslation> translate({
    required String frameId,
    required String sessionId,
    required Uint8List jpegBytes,
    required TranslationOptions options,
  }) async {
    final boundary = _createBoundary();
    final body = _encodeMultipart(boundary, jpegBytes, {
      'frameId': frameId,
      'sessionId': sessionId,
      'sourceLanguage': options.source.code,
      'targetLanguage': options.target.code,
      'mode': options.field.code,
      if (options.glossary.isNotEmpty)
        'glossary': jsonEncode([
          for (final term in options.glossary) term.toJson(),
        ]),
    });
    final responseBody = await _send(
      'POST',
      ['screen-translations'],
      contentType: 'multipart/form-data; boundary=$boundary',
      body: body,
    );

    return _decode(responseBody, ScreenTranslation.fromJson);
  }

  /// 서버에 연결되는지와 문자 인식·번역기가 준비됐는지 확인한다.
  Future<ServerHealth> checkHealth() async {
    final responseBody = await _send('GET', ['health'], timeout: _checkTimeout);
    return _decode(responseBody, ServerHealth.fromJson);
  }

  /// 접속 토큰이 맞는지 확인한다. 틀리면 [ApiErrorCode.unauthorized]로 실패한다.
  ///
  /// 상태 확인은 토큰을 검사하지 않는다. 없는 세션을 지우는 요청은 서버에 남기는
  /// 것이 없다.
  Future<void> checkToken() =>
      _send('DELETE', ['sessions', _randomHex()], timeout: _checkTimeout);

  /// 서버가 기억하는 직전 화면의 문장을 지운다.
  Future<void> deleteSession(String sessionId) async {
    await _send('DELETE', ['sessions', sessionId]);
  }

  void close() => _httpClient.close(force: true);

  Future<String> _send(
    String method,
    List<String> path, {
    String? contentType,
    Uint8List? body,
    Duration? timeout,
  }) async {
    HttpClientRequest? request;
    Future<String> exchange() async {
      final url = _baseUrl.replace(
        pathSegments: [
          ..._baseUrl.pathSegments.where((segment) => segment.isNotEmpty),
          'api',
          'v1',
          ...path,
        ],
      );
      final opened = request = await _httpClient.openUrl(method, url);
      if (_readToken?.call() case final token?) {
        // 다른 주소로 넘어가면 토큰도 함께 전달되므로 따라가지 않는다.
        opened.followRedirects = false;
        opened.headers.set(_tokenHeader, token);
      }
      if (body != null) {
        opened.headers.set(HttpHeaders.contentTypeHeader, contentType!);
        opened.contentLength = body.length;
        opened.add(body);
      }
      final response = await opened.close();
      final text = await utf8.decodeStream(response);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw _errorFrom(response, text);
      }
      return text;
    }

    try {
      return await exchange().timeout(timeout ?? this.timeout);
    } on TimeoutException catch (_, stackTrace) {
      request?.abort();
      Error.throwWithStackTrace(
        const ApiException(
          code: ApiErrorCode.timeout,
          message: 'The server did not respond in time.',
        ),
        stackTrace,
      );
    } on IOException catch (error, stackTrace) {
      Error.throwWithStackTrace(
        ApiException(
          code: ApiErrorCode.network,
          message: 'Cannot reach the server (${error.runtimeType}).',
        ),
        stackTrace,
      );
    } on FormatException catch (_, stackTrace) {
      Error.throwWithStackTrace(
        const ApiException(
          code: ApiErrorCode.invalidResponse,
          message: 'The server response is not valid UTF-8.',
        ),
        stackTrace,
      );
    }
  }

  static T _decode<T>(
    String body,
    T Function(Map<String, Object?> json) fromJson,
  ) {
    try {
      final json = jsonDecode(body);
      if (json is! Map<String, Object?>) {
        throw const FormatException('Expected a JSON object.');
      }
      return fromJson(json);
    } on FormatException catch (_, stackTrace) {
      // 응답 본문에는 화면 속 문장이 들어 있어 오류 메시지에 넣지 않는다.
      Error.throwWithStackTrace(
        const ApiException(
          code: ApiErrorCode.invalidResponse,
          message: 'The server returned an invalid response.',
        ),
        stackTrace,
      );
    }
  }

  static ApiException _errorFrom(HttpClientResponse response, String body) {
    final retryAfter = int.tryParse(
      response.headers.value(HttpHeaders.retryAfterHeader) ?? '',
    );
    var code = 'http_${response.statusCode}';
    var message = 'The server returned an error.';
    try {
      final json = jsonDecode(body);
      if (json case {
        'error': {
          'code': final String serverCode,
          'message': final String serverMessage,
        },
      }) {
        code = serverCode;
        message = serverMessage;
      }
    } on FormatException {
      // 프록시 오류처럼 JSON이 아닌 응답은 상태 코드만 사용한다.
    }
    return ApiException(
      code: code,
      message: message,
      statusCode: response.statusCode,
      retryAfter: retryAfter == null ? null : Duration(seconds: retryAfter),
    );
  }

  static String _createBoundary() => 'albino-${_randomHex()}';

  static String _randomHex() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  static Uint8List _encodeMultipart(
    String boundary,
    Uint8List jpegBytes,
    Map<String, String> fields,
  ) {
    final builder = BytesBuilder(copy: false);
    void write(String text) => builder.add(utf8.encode(text));

    fields.forEach((name, value) {
      write(
        '--$boundary\r\n'
        'Content-Disposition: form-data; name="$name"\r\n\r\n'
        '$value\r\n',
      );
    });
    write(
      '--$boundary\r\n'
      'Content-Disposition: form-data; name="image"; filename="frame.jpg"\r\n'
      'Content-Type: image/jpeg\r\n\r\n',
    );
    builder.add(jpegBytes);
    write('\r\n--$boundary--\r\n');
    return builder.takeBytes();
  }
}
