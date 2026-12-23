import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/capture/presentation/region_picker.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ScreenRect? region(Offset start, Offset end) => regionFromDrag(
    start: start,
    end: end,
    viewSize: const Size(640, 360),
    frameWidth: 1920,
    frameHeight: 1080,
  );

  test('scales a drag in any direction to frame pixels', () {
    const expected = ScreenRect(x: 300, y: 150, width: 600, height: 90);
    expect(region(const Offset(100, 50), const Offset(300, 80)), expected);
    expect(region(const Offset(300, 80), const Offset(100, 50)), expected);
  });

  test('clamps a drag that leaves the preview', () {
    expect(
      region(const Offset(600, 340), const Offset(900, 900)),
      const ScreenRect(x: 1800, y: 1020, width: 120, height: 60),
    );
  });

  test('ignores a drag that is too small to be intended', () {
    expect(region(const Offset(10, 10), const Offset(12, 40)), isNull);
  });
}
