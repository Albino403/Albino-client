import 'package:albino_client/core/errors/app_exception.dart';

abstract final class ApiErrorCode {
  static const notConfigured = 'server_not_configured';
  static const network = 'network_error';
  static const timeout = 'network_timeout';
  static const invalidResponse = 'invalid_api_response';

  /// 접속 토큰이 없거나 틀림.
  static const unauthorized = 'UNAUTHORIZED';
  static const rateLimited = 'RATE_LIMITED';
}

final class ApiException implements AppException {
  const ApiException({
    required this.code,
    required this.message,
    this.statusCode,
    this.retryAfter,
  });

  /// 서버가 보낸 오류 코드 또는 [ApiErrorCode]의 클라이언트 코드.
  @override
  final String code;

  @override
  final String message;

  /// 서버 응답을 받지 못했으면 null이다.
  final int? statusCode;

  /// 요청 제한(429)에서 서버가 안내한 대기 시간.
  final Duration? retryAfter;

  @override
  Object? get details => statusCode;

  /// 같은 요청을 다시 보내면 성공할 수 있는 일시적인 오류인지 여부.
  bool get isRetryable => switch (code) {
    ApiErrorCode.network || ApiErrorCode.timeout => true,
    _ => switch (statusCode) {
      429 || 500 || 502 || 503 || 504 => true,
      _ => false,
    },
  };

  @override
  String toString() => 'ApiException($code, $message, status: $statusCode)';
}
