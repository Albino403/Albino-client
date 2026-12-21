final class NativePlatformException implements Exception {
  const NativePlatformException({
    required this.code,
    required this.message,
    this.details,
  });

  final String code;
  final String message;
  final Object? details;

  @override
  String toString() {
    final suffix = details == null ? '' : ', details: $details';
    return 'NativePlatformException($code, $message$suffix)';
  }
}
