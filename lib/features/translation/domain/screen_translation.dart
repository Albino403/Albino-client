/// 보낸 이미지 기준 픽셀 좌표. 원점은 왼쪽 위다.
final class TextBox {
  const TextBox({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  factory TextBox.fromJson(Map<String, Object?> json) {
    return TextBox(
      x: readJsonValue<int>(json, 'x'),
      y: readJsonValue<int>(json, 'y'),
      width: readJsonValue<int>(json, 'width'),
      height: readJsonValue<int>(json, 'height'),
    );
  }

  final int x;
  final int y;
  final int width;
  final int height;

  TextBox shift(int dx, int dy) =>
      TextBox(x: x + dx, y: y + dy, width: width, height: height);

  @override
  bool operator ==(Object other) =>
      other is TextBox &&
      other.x == x &&
      other.y == y &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(x, y, width, height);
}

final class RecognizedText {
  const RecognizedText({
    required this.text,
    required this.translatedText,
    required this.confidence,
    required this.box,
    required this.cached,
    required this.language,
    this.failed = false,
  });

  factory RecognizedText.fromJson(Map<String, Object?> json) {
    return RecognizedText(
      text: readJsonValue<String>(json, 'text'),
      translatedText: readJsonValue<String?>(json, 'translatedText'),
      confidence: readJsonValue<num>(json, 'confidence').toDouble(),
      box: TextBox.fromJson(readJsonValue<Map<String, Object?>>(json, 'bbox')),
      cached: readJsonValue<bool?>(json, 'cached') ?? false,
      language: readJsonValue<String?>(json, 'language'),
      failed: readJsonValue<String?>(json, 'error') != null,
    );
  }

  final String text;

  /// 번역하지 못했거나 번역 대상 언어가 아니면 null이다.
  final String? translatedText;
  final double confidence;
  final TextBox box;

  /// 서버가 저장해 둔 번역을 다시 썼는지 여부.
  final bool cached;
  final String? language;

  /// 시간 초과나 번역기 장애로 이 문장만 번역하지 못했는지 여부.
  final bool failed;
}

final class ScreenTranslation {
  const ScreenTranslation({
    required this.frameId,
    required this.skipped,
    required this.blocks,
  });

  factory ScreenTranslation.fromJson(Map<String, Object?> json) {
    return ScreenTranslation(
      frameId: readJsonValue<String>(json, 'frameId'),
      skipped: readJsonValue<bool?>(json, 'skipped') ?? false,
      blocks: [
        for (final block in readJsonValue<List<Object?>>(json, 'blocks'))
          if (block is Map<String, Object?>)
            RecognizedText.fromJson(block)
          else
            throw const FormatException('Expected a block object.'),
      ],
    );
  }

  final String frameId;

  /// 직전과 같은 화면이라 서버가 문자 인식을 건너뛰었는지 여부.
  final bool skipped;
  final List<RecognizedText> blocks;
}

T readJsonValue<T>(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! T) {
    throw FormatException('Expected $key to be $T.');
  }
  return value;
}
