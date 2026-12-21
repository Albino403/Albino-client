abstract interface class AppException implements Exception {
  String get code;
  String get message;
  Object? get details;
}
