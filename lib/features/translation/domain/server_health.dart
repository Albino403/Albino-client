import 'package:albino_client/features/translation/domain/screen_translation.dart';

/// 번역을 시작하기 전에 확인하는 서버 준비 상태.
final class ServerHealth {
  const ServerHealth({
    required this.ocrReady,
    required this.translatorReady,
    required this.usesExampleData,
  });

  factory ServerHealth.fromJson(Map<String, Object?> json) {
    final ocr = readJsonValue<Map<String, Object?>>(json, 'ocr');
    final translator = readJsonValue<Map<String, Object?>>(json, 'translator');
    return ServerHealth(
      ocrReady: readJsonValue<bool>(ocr, 'ready'),
      translatorReady: readJsonValue<bool>(translator, 'ready'),
      usesExampleData:
          readJsonValue<bool>(json, 'mockMode') ||
          readJsonValue<String>(translator, 'provider') == 'mock',
    );
  }

  final bool ocrReady;
  final bool translatorReady;

  /// 실제 번역 대신 고정된 예시를 돌려주는 개발용 서버인지 여부.
  final bool usesExampleData;
}
