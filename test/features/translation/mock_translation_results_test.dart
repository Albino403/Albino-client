import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/translation/data/mock_translation_results.dart';
import 'package:albino_client/features/translation/domain/translation_result.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('repeats scenes and includes one without text', () async {
    final results = await mockTranslationResults(
      interval: Duration.zero,
      captureInfo: const CaptureInfo(
        targetHandle: 1,
        frameWidth: 1280,
        frameHeight: 720,
        targetBounds: ScreenRect(x: 0, y: 0, width: 1280, height: 720),
        dpi: 96,
      ),
    ).take(4).toList();

    expect(results.map((result) => result.frameId), [1, 2, 3, 4]);
    expect(results[0].items.first.translatedText, '아이템 상점');
    expect(results[2].items, isEmpty);
    expect(results[3].items, results[0].items);
  });
}
