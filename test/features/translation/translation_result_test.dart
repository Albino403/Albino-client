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

  group('tilt', () {
    const polygon = [
      [100, 50],
      [180, 110],
      [150, 150],
      [70, 90],
    ];

    test('is read from the box around slanted text', () {
      final tilt = TextTilt.fromJson(polygon, 36.9)!.shift(10, 20);
      expect(tilt.toMap(), {
        'angle': 36.9,
        'centerX': 135.0,
        'centerY': 120.0,
        'width': 100.0,
        'height': 50.0,
      });
    });

    test('turns upside down text upright but keeps vertical text', () {
      double? angle(num value) => TextTilt.fromJson(polygon, value)?.angle;
      expect(angle(170), -10);
      expect(angle(-170), 10);
      expect(angle(91), 91);
      expect(angle(-90), -90);
      expect(angle(180), isNull);
      expect(angle(2.9), isNull);
      expect(angle(-3), -3);
    });

    test('is ignored when the server value is missing or broken', () {
      expect(TextTilt.fromJson(null, 20), isNull);
      expect(TextTilt.fromJson(polygon, null), isNull);
      expect(TextTilt.fromJson(polygon, 181), isNull);
      expect(TextTilt.fromJson(polygon, double.nan), isNull);
      expect(TextTilt.fromJson(polygon.take(3).toList(), 20), isNull);
      expect(
        TextTilt.fromJson([
          for (final _ in polygon) [1, 1],
        ], 20),
        isNull,
      );
      expect(
        TextTilt.fromJson([
          for (final _ in polygon) ['1', 1],
        ], 20),
        isNull,
      );
    });
  });

  test('has no language when none was recognized', () {
    expect(result([]).detectedLanguage, isNull);
    expect(result([null, 'und', 'und']).detectedLanguage, isNull);
    expect(result(['und', 'und', 'en']).detectedLanguage, 'en');
  });
}
