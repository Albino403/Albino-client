import 'dart:math';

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

/// 기울어진 글자를 감싸는 상자. 좌표는 [TextBox]와 같다. (OVL-08)
final class TextTilt {
  const TextTilt({
    required this.angle,
    required this.centerX,
    required this.centerY,
    required this.width,
    required this.height,
  });

  /// 인식할 때마다 조금씩 달라지는 각도에 번역이 흔들리지 않게 한다.
  static const _minAngle = 3;

  /// 세로 글자(±90도)의 방향이 오차로 뒤바뀌지 않도록 90도보다 크게 둔다.
  static const _maxAngle = 100;

  /// 수평으로 그릴 글자이거나 값이 계약과 다르면 null이다.
  static TextTilt? fromJson(Object? polygon, Object? angle) {
    if (angle is! num || !(angle.abs() <= 180)) return null;
    if (polygon is! List<Object?> || polygon.length != 4) return null;
    final points = <Point<double>>[];
    for (final point in polygon) {
      if (point case [final num x, final num y] when x.isFinite && y.isFinite) {
        points.add(Point(x.toDouble(), y.toDouble()));
      } else {
        return null;
      }
    }
    // 뒤집힌 글자의 번역은 읽을 수 있게 바로 세운다.
    final upright = angle.abs() > _maxAngle ? angle - 180 * angle.sign : angle;
    // 점은 읽는 방향의 왼쪽 위부터 시계 방향이다.
    final width = points[0].distanceTo(points[1]);
    final height = points[0].distanceTo(points[3]);
    if (upright.abs() < _minAngle || width < 1 || height < 1) return null;
    return TextTilt(
      angle: upright.toDouble(),
      centerX: (points[0].x + points[2].x) / 2,
      centerY: (points[0].y + points[2].y) / 2,
      width: width,
      height: height,
    );
  }

  /// 시계 방향 각도(도). 0은 수평이다.
  final double angle;
  final double centerX;
  final double centerY;

  /// 글자를 읽는 방향의 길이와 그에 수직인 길이.
  final double width;
  final double height;

  TextTilt shift(int dx, int dy) => TextTilt(
    angle: angle,
    centerX: centerX + dx,
    centerY: centerY + dy,
    width: width,
    height: height,
  );

  Map<String, Object> toMap() => {
    'angle': angle,
    'centerX': centerX,
    'centerY': centerY,
    'width': width,
    'height': height,
  };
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
    this.tilt,
  });

  factory RecognizedText.fromJson(Map<String, Object?> json) {
    return RecognizedText(
      text: readJsonValue<String>(json, 'text'),
      translatedText: readJsonValue<String?>(json, 'translatedText'),
      confidence: readJsonValue<num>(json, 'confidence').toDouble(),
      box: TextBox.fromJson(readJsonValue<Map<String, Object?>>(json, 'bbox')),
      cached: readJsonValue<bool?>(json, 'cached') ?? false,
      language: readJsonValue<String?>(json, 'language'),
      failed: switch (readJsonValue<String?>(json, 'error')) {
        // 번역할 수 없는 언어는 다시 요청해도 결과가 같다.
        null || 'UNSUPPORTED_LANGUAGE' => false,
        _ => true,
      },
      tilt: TextTilt.fromJson(json['polygon'], json['angle']),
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

  /// 글자가 기울어졌을 때의 상자. 수평이면 null이다.
  final TextTilt? tilt;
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
