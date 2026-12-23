enum CaptureTargetKind { window, monitor }

/// 물리 픽셀 기준의 가상 화면 좌표. 보조 모니터에서는 음수가 될 수 있다.
final class ScreenRect {
  const ScreenRect({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  factory ScreenRect.fromMap(Map<Object?, Object?> map) {
    final rect = ScreenRect(
      x: readNativeValue<int>(map, 'x'),
      y: readNativeValue<int>(map, 'y'),
      width: readNativeValue<int>(map, 'width'),
      height: readNativeValue<int>(map, 'height'),
    );
    if (rect.width <= 0 || rect.height <= 0) {
      throw const FormatException('Expected a positive width and height.');
    }
    return rect;
  }

  final int x;
  final int y;
  final int width;
  final int height;

  @override
  bool operator ==(Object other) =>
      other is ScreenRect &&
      other.x == x &&
      other.y == y &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(x, y, width, height);
}

final class CaptureTarget {
  const CaptureTarget({
    required this.kind,
    required this.handle,
    required this.title,
    required this.bounds,
    required this.dpi,
    required this.isPrimary,
  });

  factory CaptureTarget.fromMap(Map<Object?, Object?> map) {
    final kind = readNativeValue<String>(map, 'kind');
    return CaptureTarget(
      kind: switch (kind) {
        'window' => CaptureTargetKind.window,
        'monitor' => CaptureTargetKind.monitor,
        _ => throw FormatException('Unknown capture target kind: $kind.'),
      },
      handle: readNativeValue<int>(map, 'handle'),
      title: readNativeValue<String>(map, 'title'),
      bounds: ScreenRect.fromMap(map),
      dpi: readNativeValue<int>(map, 'dpi'),
      isPrimary: readNativeValue<bool>(map, 'isPrimary'),
    );
  }

  final CaptureTargetKind kind;

  /// 창이면 HWND, 모니터면 HMONITOR 값이다.
  final int handle;
  final String title;
  final ScreenRect bounds;

  /// 배율 100%는 96이다.
  final int dpi;

  /// 주 모니터 여부. 창은 항상 false다.
  final bool isPrimary;
}

T readNativeValue<T>(Map<Object?, Object?> map, String key) {
  final value = map[key];
  if (value is! T) {
    throw FormatException('Expected $key to be $T.');
  }
  return value;
}
