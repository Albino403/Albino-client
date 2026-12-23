import 'package:albino_client/core/platform/native_channel.dart';
import 'package:flutter/foundation.dart';

/// Buttons of the small control window. [command] is sent between the engines.
enum OverlayMove {
  up('moveUp', '번역 위로 옮기기', 0, -1),
  down('moveDown', '번역 아래로 옮기기', 0, 1),
  left('moveLeft', '번역 왼쪽으로 옮기기', -1, 0),
  right('moveRight', '번역 오른쪽으로 옮기기', 1, 0),
  reset('moveReset', '번역 위치 초기화', 0, 0);

  const OverlayMove(this.command, this.label, this.dx, this.dy);

  final String command;
  final String label;
  final int dx, dy;

  static OverlayMove? fromCommand(String command) =>
      values.where((move) => move.command == command).firstOrNull;
}

/// How far every translation is moved from its original text, in percent of the
/// target's width and height. (OVL-09)
@immutable
final class OverlayOffset {
  const OverlayOffset([this.x = 0, this.y = 0]);

  /// Unknown values become the default ones.
  factory OverlayOffset.fromJson(Object? json) {
    if (json is! Map<String, Object?>) return const OverlayOffset();
    int read(String key) => switch (json[key]) {
      final int value when value.abs() <= limit => value,
      _ => 0,
    };
    return OverlayOffset(read('x'), read('y'));
  }

  static const limit = 50;

  final int x, y;

  OverlayOffset moved(OverlayMove move) => move == OverlayMove.reset
      ? const OverlayOffset()
      : OverlayOffset(
          (x + move.dx).clamp(-limit, limit),
          (y + move.dy).clamp(-limit, limit),
        );

  Map<String, Object> toJson() => {'x': x, 'y': y};

  /// The native renderer keeps the offset until the app closes.
  Future<void> apply(NativeChannel channel) =>
      channel.invoke<void>('overlay.setOffset', {'x': x / 100, 'y': y / 100});

  @override
  bool operator ==(Object other) =>
      other is OverlayOffset && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);
}
