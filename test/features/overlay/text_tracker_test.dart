import 'dart:math';
import 'dart:typed_data';

import 'package:albino_client/features/capture/domain/gray_image.dart';
import 'package:albino_client/features/overlay/text_tracker.dart';
import 'package:albino_client/features/translation/domain/screen_translation.dart';
import 'package:flutter_test/flutter_test.dart';

const _width = 640;
const _height = 360;

/// A screen of the original size with letter-like strokes, shrunk as the native
/// side does it.
class _Screen {
  _Screen({this.scale = 1})
    : _pixels = Uint8List(_width * _height * scale * scale)
        ..fillRange(0, _width * _height * scale * scale, 40);

  final int scale;
  final Uint8List _pixels;
  int get width => _width * scale;
  int get height => _height * scale;

  void _set(int x, int y, int value) {
    if (x >= 0 && y >= 0 && x < width && y < height) {
      _pixels[y * width + x] = value;
    }
  }

  /// Draws the text with number [seed]. The same seed looks the same.
  void text(int seed, TextBox box) {
    final random = Random(seed);
    for (var x = 0; x < box.width; x += 5 * scale) {
      for (var stroke = 0; stroke < 3; stroke++) {
        final vertical = random.nextBool();
        final offset = random.nextInt(vertical ? 4 * scale : box.height);
        for (var i = 0; i < (vertical ? box.height : 4 * scale); i++) {
          for (var thick = 0; thick < scale; thick++) {
            _set(
              box.x + x + (vertical ? offset + thick : i),
              box.y + (vertical ? i : offset + thick),
              220,
            );
          }
        }
      }
    }
  }

  void noise(int seed) {
    final random = Random(seed);
    for (var i = 0; i < _pixels.length; i++) {
      _pixels[i] = random.nextInt(256);
    }
  }

  GrayImage get image {
    final gray = Uint8List(_width * _height);
    for (var y = 0; y < _height; y++) {
      for (var x = 0; x < _width; x++) {
        var sum = 0;
        for (var i = 0; i < scale * scale; i++) {
          sum +=
              _pixels[(y * scale + i ~/ scale) * width + x * scale + i % scale];
        }
        gray[y * _width + x] = sum ~/ (scale * scale);
      }
    }
    return GrayImage(
      width: _width,
      height: _height,
      scale: scale,
      pixels: gray,
    );
  }
}

TextBox _box(int x, int y, {int width = 120, int height = 14}) =>
    TextBox(x: x, y: y, width: width, height: height);

void main() {
  /// Lines of a page; line [i] has the seed [i].
  final lines = [for (var i = 0; i < 8; i++) _box(40, 60 + i * 30)];

  GrayImage page({int dx = 0, int dy = 0, Iterable<int>? visible}) {
    final screen = _Screen();
    for (final i in visible ?? Iterable<int>.generate(lines.length)) {
      final box = lines[i];
      screen.text(i, _box(box.x + dx, box.y + dy));
    }
    return screen.image;
  }

  test('keeps a still screen in place', () {
    expect(
      TextTracker(page(), lines).update(page()),
      everyElement((x: 0, y: 0)),
    );
  });

  for (final (dx, dy) in [(0, -45), (0, 70), (150, 0), (5, -4)]) {
    test('follows a move by $dx, $dy', () {
      expect(
        TextTracker(page(), lines).update(page(dx: dx, dy: dy)),
        everyElement((x: dx, y: dy)),
      );
    });
  }

  test('follows several moves from the same reference', () {
    final tracker = TextTracker(page(), lines);
    for (final dy in [-20, -44, -10, 0]) {
      expect(tracker.update(page(dy: dy)), everyElement((x: 0, y: dy)));
    }
  });

  test('a fixed header stays while the page scrolls', () {
    final header = _box(300, 10);
    GrayImage screen(int dy) {
      final screen = _Screen()..text(99, header);
      for (final (i, box) in lines.indexed) {
        screen.text(i, _box(box.x, box.y + dy));
      }
      return screen.image;
    }

    final moves = TextTracker(screen(0), [
      header,
      ...lines,
    ]).update(screen(-15));
    expect(moves.first, (x: 0, y: 0));
    expect(moves.skip(1), everyElement((x: 0, y: -15)));
  });

  test('hides texts that scrolled out of sight until they return', () {
    final tracker = TextTracker(page(), lines);
    final moves = tracker.update(page(dy: -100));
    // The first two lines start at 60 and 90.
    expect(moves.take(2), [null, null]);
    expect(moves.skip(2), everyElement((x: 0, y: -100)));
    expect(tracker.update(page()), everyElement((x: 0, y: 0)));
  });

  test('finds a scroll that moved most texts out of sight', () {
    expect(TextTracker(page(), lines).update(page(dy: -190)), [
      ...List.filled(5, null),
      ...List.filled(3, (x: 0, y: -190)),
    ]);
  });

  test('an unrecognizable screen does not hide or move anything', () {
    final tracker = TextTracker(page(), lines);
    for (var seed = 0; seed < 3; seed++) {
      expect(
        tracker.update((_Screen()..noise(seed)).image),
        everyElement((x: 0, y: 0)),
      );
    }
    // One changed text does not disappear while the others stay.
    expect(
      tracker.update(page(visible: [1, 2, 3, 4, 5, 6, 7])),
      everyElement((x: 0, y: 0)),
    );
  });

  test('converts moves to the original size', () {
    for (final (scale, dy) in [(2, -31), (3, 50), (3, -64)]) {
      GrayImage screen(int dy) {
        final screen = _Screen(scale: scale);
        for (final (i, box) in lines.indexed) {
          screen.text(
            i,
            TextBox(
              x: box.x * scale,
              y: box.y * scale + dy,
              width: box.width * scale,
              height: box.height * scale,
            ),
          );
        }
        return screen.image;
      }

      final moves = TextTracker(screen(0), [
        for (final box in lines)
          TextBox(
            x: box.x * scale,
            y: box.y * scale,
            width: box.width * scale,
            height: box.height * scale,
          ),
      ]).update(screen(dy));
      for (final move in moves) {
        expect(move!.x.abs(), lessThan(scale), reason: '$scale $dy');
        expect((move.y - dy).abs(), lessThan(scale), reason: '$scale $dy');
      }
    }
  });

  test('ignores an image of another size and empty or plain boxes', () {
    final small = GrayImage(
      width: 2,
      height: 1,
      scale: 1,
      pixels: Uint8List(2),
    );
    expect(TextTracker(page(), lines).update(small), hasLength(lines.length));
    expect(TextTracker(page(), []).update(page()), isEmpty);
    expect(
      TextTracker(page(), [
        _box(600, 350, width: 100),
        _box(700, 400),
      ]).update(page(dy: 5)),
      everyElement((x: 0, y: 0)),
    );
  });

  test('stays fast on a busy screen', () {
    final boxes = [
      for (var i = 0; i < 256; i++) _box(i % 5 * 125, i ~/ 5 * 6 + 5),
    ];
    final tracker = TextTracker((_Screen()..noise(1)).image, boxes);
    final other = (_Screen()..noise(2)).image;
    final clock = Stopwatch()..start();
    for (var i = 0; i < 5; i++) {
      tracker.update(other);
    }
    // Far above the usual time, to stay reliable on a slow machine.
    expect(clock.elapsedMilliseconds, lessThan(5000));
    printOnFailure('${clock.elapsedMilliseconds} ms');
  });
}
