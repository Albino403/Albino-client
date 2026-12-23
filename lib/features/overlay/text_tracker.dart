import 'dart:math' as math;
import 'dart:typed_data';

import 'package:albino_client/features/capture/domain/gray_image.dart';
import 'package:albino_client/features/translation/domain/screen_translation.dart';

/// Distance that a text moved, in pixels of the captured frame.
typedef TextMove = ({int x, int y});

/// Finds where the texts of a translated image are in later images. (OCR-07)
///
/// Every text is compared by itself, so a fixed menu stays while the page next
/// to it scrolls. Size changes and rotation are not followed.
final class TextTracker {
  /// [boxes] use the pixels of the original image that [reference] shows.
  TextTracker(GrayImage reference, Iterable<TextBox> boxes)
    : this._(_smooth(reference), boxes);

  TextTracker._(this._reference, Iterable<TextBox> boxes)
    : _texts = [for (final box in boxes) _Text(_reference, box)];

  static const _still = (x: 0, y: 0);

  /// Costs relative to the contrast of the text. Zero is the same image and
  /// about one is an unrelated image.
  static const _sameCost = 0.2;
  static const _maxCost = 0.45;

  /// Reach of the search in both directions at once. Long moves are found only
  /// along one axis, as scrolling does.
  static const _nearby = 6;

  /// Long searches per image, so that a busy screen cannot block the app.
  static const _maxSearches = 4;

  final GrayImage _reference;
  final List<_Text> _texts;
  int _firstSearch = 0;

  /// The move of every text since the reference image. Null means that the text
  /// scrolled out of sight or was replaced, so its translation must be hidden.
  List<TextMove?> update(GrayImage current) {
    if (current.width == _reference.width &&
        current.height == _reference.height &&
        current.scale == _reference.scale) {
      _match(_smooth(current));
    }
    final scale = _reference.scale;
    return [
      for (final text in _texts)
        text.hidden ? null : (x: text.move.x * scale, y: text.move.y * scale),
    ];
  }

  /// Blurs with the weights 1-2-1 in both directions. A move that is no
  /// multiple of the scale changes how thin strokes are shrunk; without this
  /// they would no longer look the same.
  static GrayImage _smooth(GrayImage image) {
    final GrayImage(:width, :height, :pixels) = image;
    final rows = Uint16List(pixels.length);
    for (var y = 0, i = 0; y < height; y++) {
      final last = i + width - 1;
      var left = pixels[i], center = left;
      for (; i <= last; i++) {
        final right = i < last ? pixels[i + 1] : center;
        rows[i] = left + 2 * center + right;
        left = center;
        center = right;
      }
    }
    final smooth = Uint8List(pixels.length);
    for (var i = 0; i < smooth.length; i++) {
      final up = i < width ? rows[i] : rows[i - width];
      final down = i + width < rows.length ? rows[i + width] : rows[i];
      smooth[i] = (up + 2 * rows[i] + down) >> 4;
    }
    return GrayImage(
      width: width,
      height: height,
      scale: image.scale,
      pixels: smooth,
    );
  }

  /// Starts with texts from all over the screen, because neighbors often left
  /// it together. Every image starts with other ones.
  Iterable<_Text> _spread(List<_Text> texts) sync* {
    final step = (texts.length / _maxSearches).ceil();
    final first = _firstSearch++;
    for (var offset = 0; offset < step; offset++) {
      for (var i = offset; i < texts.length; i += step) {
        yield texts[(first + i) % texts.length];
      }
    }
  }

  void _match(GrayImage current) {
    final lost = <_Text>[];
    // Texts mostly move together, so moves that fit one text are tried first.
    final moves = <TextMove>{};
    for (final text in _texts) {
      text.found = text.tryMoves(current, [text.move], _sameCost);
      text.found ? moves.add(text.move) : lost.add(text);
    }
    var searches = 0;
    for (final text in _spread(lost)) {
      text.found =
          text.tryMoves(current, moves, _sameCost) ||
          text.searchNear(current, moves, _maxCost);
      if (!text.found && text.trackable && searches < _maxSearches) {
        searches++;
        text.found = text.search(current, _nearby, _maxCost);
      }
      if (text.found) moves.add(text.move);
    }

    // A move found by a later search can also fit an earlier text.
    for (final text in lost) {
      if (!text.found) text.found = text.searchNear(current, moves, _maxCost);
    }

    // An animated background also makes texts unrecognizable. Their
    // translations are hidden only when most of the others have scrolled.
    final found = _texts.where((text) => text.found);
    final moved = found.where((text) => text.move != _still).length;
    final scrolled = moved * 2 > found.length;
    for (final text in _texts) {
      if (text.found) {
        text.hidden = false;
      } else if (scrolled) {
        text.hidden = true;
      }
    }
  }
}

/// Sample points of one text and its latest position.
final class _Text {
  _Text._(this._xs, this._ys, this._values, this._contrast);

  factory _Text(GrayImage image, TextBox box) {
    final scale = image.scale;
    final left = (box.x ~/ scale).clamp(0, image.width);
    final top = (box.y ~/ scale).clamp(0, image.height);
    final right = ((box.x + box.width) / scale).ceil().clamp(left, image.width);
    final bottom = ((box.y + box.height) / scale).ceil().clamp(
      top,
      image.height,
    );
    final area = (right - left) * (bottom - top);
    final step = math.max(1, math.sqrt(area / _maxPoints).ceil());
    final xs = <int>[], ys = <int>[], values = <int>[];
    for (var y = top; y < bottom; y += step) {
      for (var x = left; x < right; x += step) {
        xs.add(x);
        ys.add(y);
        values.add(image.pixels[y * image.width + x]);
      }
    }
    var contrast = 0.0;
    if (values.isNotEmpty) {
      final mean = values.reduce((a, b) => a + b) / values.length;
      for (final value in values) {
        contrast += (value - mean).abs();
      }
      contrast /= values.length;
    }
    // Spread out, so that a wrong place is rejected after a few points.
    final order = List.generate(values.length, (i) => i)
      ..shuffle(math.Random(1));
    Int32List shuffled(List<int> list) =>
        Int32List.fromList([for (final i in order) list[i]]);
    return _Text._(shuffled(xs), shuffled(ys), shuffled(values), contrast);
  }

  static const _maxPoints = 256;
  static const _minPoints = 12;

  /// Below this the box is a plain area that looks the same everywhere.
  static const _minContrast = 4.0;

  final Int32List _xs, _ys, _values;
  final double _contrast;

  /// In pixels of the gray image.
  TextMove move = TextTracker._still;
  bool found = true;
  bool hidden = false;

  bool get trackable =>
      _values.length >= _minPoints && _contrast >= _minContrast;

  /// Moves to the best of [moves] when it costs at most [limit].
  bool tryMoves(GrayImage image, Iterable<TextMove> moves, double limit) {
    if (!trackable) return false;
    TextMove? best;
    var bestCost = limit;
    for (final candidate in moves) {
      final cost = _cost(image, candidate.x, candidate.y, bestCost);
      if (cost < bestCost || (best == null && cost <= limit)) {
        best = candidate;
        bestCost = cost;
      }
    }
    if (best == null) return false;
    move = best;
    return true;
  }

  /// Looks one pixel around each of [moves].
  bool searchNear(GrayImage image, Iterable<TextMove> moves, double limit) =>
      tryMoves(image, [
        for (final move in moves)
          for (var y = -1; y <= 1; y++)
            for (var x = -1; x <= 1; x++) (x: move.x + x, y: move.y + y),
      ], limit);

  /// Looks around the latest position and then along both axes.
  bool search(GrayImage image, int nearby, double limit) {
    var best = move;
    var bestCost = double.infinity;
    void visit(int x, int y) {
      final cost = _cost(image, x, y, math.min(bestCost, limit));
      if (cost < bestCost) {
        best = (x: x, y: y);
        bestCost = cost;
      }
    }

    void around(TextMove center, int reach) {
      for (var y = -reach; y <= reach; y++) {
        for (var x = -reach; x <= reach; x++) {
          visit(center.x + x, center.y + y);
        }
      }
    }

    final from = move;
    around(from, nearby);
    if (bestCost > TextTracker._sameCost) {
      for (var y = -image.height; y <= image.height; y++) {
        visit(from.x, y);
      }
      for (var x = -image.width; x <= image.width; x++) {
        visit(x, from.y);
      }
      around(best, 1);
    }
    if (bestCost > limit) return false;
    move = best;
    return true;
  }

  /// Mean difference relative to the contrast. Infinite when it exceeds
  /// [limit] or when less than half of the text is inside the image.
  double _cost(GrayImage image, int dx, int dy, double limit) {
    final pixels = image.pixels;
    final width = image.width, height = image.height;
    final total = _values.length;
    final maxSum = limit * _contrast * total;
    var sum = 0, inside = 0;
    for (var i = 0; i < total; i++) {
      final x = _xs[i] + dx, y = _ys[i] + dy;
      if (x < 0 || y < 0 || x >= width || y >= height) {
        if ((i + 1 - inside) * 2 > total) return double.infinity;
        continue;
      }
      inside++;
      sum += (pixels[y * width + x] - _values[i]).abs();
      if (sum > maxSum) return double.infinity;
    }
    final cost = sum / inside / _contrast;
    return cost > limit ? double.infinity : cost;
  }
}
