import 'dart:math' as math;

import 'package:albino_client/features/translation/domain/screen_translation.dart';

/// Capture-local physical pixels. The capture may be resized independently of
/// the target client area. Screen origins are supplied separately.
final class PixelBox {
  const PixelBox(this.x, this.y, this.width, this.height);

  final double x, y, width, height;

  bool get valid =>
      x.isFinite &&
      y.isFinite &&
      width.isFinite &&
      height.isFinite &&
      width > 0 &&
      height > 0 &&
      (x + width).isFinite &&
      (y + height).isFinite;

  Map<String, Object> toMap() => {
    'x': x,
    'y': y,
    'width': width,
    'height': height,
  };

  static PixelBox? fromMap(Object? value) {
    if (value is! Map<Object?, Object?>) return null;
    final x = value['x'], y = value['y'];
    final width = value['width'], height = value['height'];
    if (x is! num || y is! num || width is! num || height is! num) return null;
    final box = PixelBox(
      x.toDouble(),
      y.toDouble(),
      width.toDouble(),
      height.toDouble(),
    );
    return box.valid ? box : null;
  }
}

final class TranslationItem {
  const TranslationItem(
    this.text,
    this.translatedText,
    this.box,
    this.confidence, {
    this.tilt,
  });

  final String text, translatedText;
  final PixelBox box;
  final double confidence;

  /// The slanted box to draw in instead of [box], or null for level text.
  final TextTilt? tilt;

  Map<String, Object> toMap() => {
    'text': text,
    'translatedText': translatedText,
    'bbox': box.toMap(),
    'tilt': ?tilt?.toMap(),
    'confidence': confidence,
  };

  static TranslationItem? fromMap(Object? value) {
    if (value is! Map<Object?, Object?>) return null;
    final text = value['text'], translated = value['translatedText'];
    final confidence = value['confidence'];
    final box = PixelBox.fromMap(value['bbox']);
    if (text is! String ||
        translated is! String ||
        translated.trim().isEmpty ||
        confidence is! num ||
        !confidence.isFinite ||
        confidence < 0 ||
        confidence > 1 ||
        box == null) {
      return null;
    }
    return TranslationItem(text, translated, box, confidence.toDouble());
  }
}

final class TranslationFrame {
  TranslationFrame(
    this.id,
    this.width,
    this.height,
    Iterable<TranslationItem> items,
  ) : items = List.unmodifiable(items);

  final int id, width, height;
  final List<TranslationItem> items;

  Map<String, Object> toMap() => {
    'frameId': id,
    'captureInfo': {'width': width, 'height': height},
    'items': items.map((item) => item.toMap()).toList(),
  };

  static TranslationFrame? fromMap(Object? value) {
    if (value is! Map<Object?, Object?>) return null;
    final id = value['frameId'],
        info = value['captureInfo'],
        items = value['items'];
    if (id is! int ||
        id < 0 ||
        info is! Map<Object?, Object?> ||
        items is! List) {
      return null;
    }
    final width = info['width'], height = info['height'];
    if (width is! int || height is! int || width <= 0 || height <= 0) {
      return null;
    }
    return TranslationFrame(
      id,
      width,
      height,
      items.map(TranslationItem.fromMap).whereType<TranslationItem>(),
    );
  }
}

/// Maps a capture box into target-client pixels, clipping at capture edges.
/// Add the target screen origin only when screen coordinates are needed.
PixelBox? mapCaptureBox(
  PixelBox box,
  int captureWidth,
  int captureHeight,
  int clientWidth,
  int clientHeight,
) {
  if (!box.valid ||
      captureWidth <= 0 ||
      captureHeight <= 0 ||
      clientWidth <= 0 ||
      clientHeight <= 0) {
    return null;
  }
  final left = math.max(0.0, box.x);
  final top = math.max(0.0, box.y);
  final right = math.min(captureWidth.toDouble(), box.x + box.width);
  final bottom = math.min(captureHeight.toDouble(), box.y + box.height);
  if (right <= left || bottom <= top) return null;
  final sx = clientWidth / captureWidth, sy = clientHeight / captureHeight;
  return PixelBox(
    left * sx,
    top * sy,
    (right - left) * sx,
    (bottom - top) * sy,
  );
}

/// Projects into physical desktop pixels. Origins may be negative on Windows.
PixelBox? mapCaptureBoxToScreen(
  PixelBox box,
  int captureWidth,
  int captureHeight,
  int clientWidth,
  int clientHeight,
  int screenX,
  int screenY,
) {
  final local = mapCaptureBox(
    box,
    captureWidth,
    captureHeight,
    clientWidth,
    clientHeight,
  );
  if (local == null) return null;
  return PixelBox(
    local.x + screenX,
    local.y + screenY,
    local.width,
    local.height,
  );
}

/// Frame IDs increase within one capture session. Reset on a new session.
final class FrameSequence {
  int? _last;
  bool canAccept(int id) => id >= 0 && (_last == null || id > _last!);
  bool accept(int id) {
    if (!canAccept(id)) return false;
    _last = id;
    return true;
  }

  void reset() => _last = null;
}

TranslationFrame mockTranslationFrame(int id) =>
    TranslationFrame(id, 1920, 1080, const [
      TranslationItem('Start Game', '게임 시작', PixelBox(100, 200, 150, 40), 0.98),
      TranslationItem('Settings', '설정', PixelBox(100, 260, 150, 40), 0.96),
    ]);
