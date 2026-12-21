import 'package:albino_client/core/errors/app_exception.dart';

final class NativePlatformException implements AppException {
  const NativePlatformException({
    required this.code,
    required this.message,
    this.details,
  });

  @override
  final String code;

  @override
  final String message;

  @override
  final Object? details;

  @override
  String toString() {
    final suffix = details == null ? '' : ', details: $details';
    return 'NativePlatformException($code, $message$suffix)';
  }
}
