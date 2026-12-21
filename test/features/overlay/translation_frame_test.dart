import 'package:albino_client/features/overlay/translation_frame.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('projects physical pixels at monitor scales and negative origins', () {
    for (final percent in [100, 125, 150]) {
      final client = 100 * percent ~/ 100;
      final box = mapCaptureBoxToScreen(
        const PixelBox(10, 20, 30, 40),
        100,
        100,
        client,
        client,
        -1920,
        -100,
      )!;
      expect(box.x, -1920 + 10 * percent / 100);
      expect(box.y, -100 + 20 * percent / 100);
      expect(box.width, 30 * percent / 100);
      expect(box.height, 40 * percent / 100);
    }
  });
  test('decodes valid items and drops malformed boxes', () {
    final frame = TranslationFrame.fromMap({
      'frameId': 4,
      'captureInfo': {'width': 1920, 'height': 1080},
      'items': [
        {
          'text': 'Start',
          'translatedText': '시작',
          'bbox': {'x': 100, 'y': 200, 'width': 150, 'height': 40},
          'confidence': 0.98,
        },
        {
          'text': 'bad',
          'translatedText': '오류',
          'bbox': {'x': 0, 'y': 0, 'width': -1, 'height': 2},
          'confidence': 1,
        },
      ],
    });
    expect(frame?.id, 4);
    expect(frame?.items.single.translatedText, '시작');
    expect(TranslationFrame.fromMap({'frameId': -1}), isNull);
    expect(
      TranslationFrame.fromMap({
        'frameId': 0,
        'captureInfo': {'width': 1, 'height': 1},
        'items': [],
      })?.items,
      isEmpty,
    );
  });

  test(
    'maps and clips capture pixels to client pixels without DPI scaling',
    () {
      final box = mapCaptureBox(
        const PixelBox(-10, 20, 60, 40),
        100,
        100,
        150,
        125,
      )!;
      expect([box.x, box.y, box.width, box.height], [0, 25, 75, 50]);
      expect(
        mapCaptureBox(const PixelBox(110, 0, 5, 5), 100, 100, 150, 125),
        isNull,
      );
      expect(
        mapCaptureBox(const PixelBox(double.nan, 0, 1, 1), 1, 1, 1, 1),
        isNull,
      );
      expect(mapCaptureBox(const PixelBox(0, 0, 1, 1), 0, 1, 1, 1), isNull);
    },
  );

  test('rejects duplicate and out-of-order frames until session reset', () {
    final sequence = FrameSequence();
    expect(sequence.accept(2), isTrue);
    expect(sequence.accept(2), isFalse);
    expect(sequence.accept(1), isFalse);
    expect(sequence.accept(-1), isFalse);
    expect(sequence.accept(3), isTrue);
    sequence.reset();
    expect(sequence.accept(0), isTrue);
    expect(mockTranslationFrame(0).items, hasLength(2));
  });
}
