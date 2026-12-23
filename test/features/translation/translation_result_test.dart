import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/translation/domain/screen_translation.dart';
import 'package:albino_client/features/translation/domain/translation_result.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TranslationResult result(List<String?> languages) => TranslationResult(
    frameId: 1,
    captureInfo: const CaptureInfo(
      targetHandle: 1,
      frameWidth: 10,
      frameHeight: 10,
      targetBounds: ScreenRect(x: 0, y: 0, width: 10, height: 10),
      dpi: 96,
    ),
    items: [
      for (final language in languages)
        TranslatedItem(
          text: 'a',
          translatedText: 'b',
          box: const TextBox(x: 0, y: 0, width: 1, height: 1),
          confidence: 1,
          language: language,
        ),
    ],
  );

  test('uses the language found in most sentences', () {
    expect(result(['en', 'ja', 'ja', null]).detectedLanguage, 'ja');
  });

  test('has no language when none was recognized', () {
    expect(result([]).detectedLanguage, isNull);
    expect(result([null, 'und', 'und']).detectedLanguage, isNull);
    expect(result(['und', 'und', 'en']).detectedLanguage, 'en');
  });
}
