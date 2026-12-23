import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

enum OverlayTextSize {
  normal('보통', 1),
  large('크게', 1.4),
  extraLarge('아주 크게', 1.8);

  const OverlayTextSize(this.label, this.scale);

  final String label;

  /// Relative to the size that fits the original text box.
  final double scale;
}

/// Colors of translated text over the target. High contrast replaces them.
@immutable
final class OverlayColors {
  const OverlayColors({
    this.text = const Color(0xffffffff),
    this.background = const Color(0xff171b27),
    this.opacity = 1,
  });

  /// Unknown values become the default ones.
  factory OverlayColors.fromJson(Object? json) {
    const defaults = OverlayColors();
    if (json is! Map<String, Object?>) return defaults;
    Color color(String key, Color fallback) => switch (json[key]) {
      final int value when value >= 0 && value <= 0xffffff => Color(
        value | 0xff000000,
      ),
      _ => fallback,
    };
    return OverlayColors(
      text: color('textColor', defaults.text),
      background: color('backgroundColor', defaults.background),
      opacity: switch (json['backgroundOpacity']) {
        final num value when value >= 0 && value <= 1 => value.toDouble(),
        _ => defaults.opacity,
      },
    );
  }

  final Color text;
  final Color background;

  /// How much the background hides. The text itself always stays opaque.
  final double opacity;

  Map<String, Object> toJson() => {
    'textColor': text.toARGB32() & 0xffffff,
    'backgroundColor': background.toARGB32() & 0xffffff,
    'backgroundOpacity': opacity,
  };

  /// The native renderer keeps the colors until the app closes.
  Future<void> apply(NativeChannel channel) =>
      channel.invoke<void>('overlay.setColors', toJson());

  @override
  bool operator ==(Object other) =>
      other is OverlayColors &&
      other.text == text &&
      other.background == background &&
      other.opacity == opacity;

  @override
  int get hashCode => Object.hash(text, background, opacity);
}

/// Owns the look of translated text. The native renderer keeps the applied
/// style until the app closes, so a new controller starts from [load].
final class OverlayStyleController extends ChangeNotifier {
  OverlayStyleController({NativeChannel? channel})
    : _channel = channel ?? NativeChannel();

  final NativeChannel _channel;
  OverlayTextSize textSize = OverlayTextSize.normal;
  bool highContrast = false;

  /// Set when the overlay did not accept the latest choice.
  String? errorCode;
  int _changes = 0;
  bool _disposed = false;

  Future<void> load() async {
    final changes = _changes;
    try {
      final style = await _channel.invoke<Object?>('overlay.getStyle');
      // A choice made while loading wins.
      if (_disposed || changes != _changes) return;
      if (style is! Map<Object?, Object?>) return;
      final scale = style['textScale'];
      for (final size in OverlayTextSize.values) {
        if (size.scale == scale) textSize = size;
      }
      highContrast = style['highContrast'] == true;
      notifyListeners();
    } on NativePlatformException {
      // The defaults match a fresh renderer. A failed change is reported.
    }
  }

  Future<void> update({OverlayTextSize? textSize, bool? highContrast}) async {
    this.textSize = textSize ?? this.textSize;
    this.highContrast = highContrast ?? this.highContrast;
    final change = ++_changes;
    notifyListeners();
    String? error;
    try {
      await _channel.invoke<void>('overlay.setStyle', {
        'textScale': this.textSize.scale,
        'highContrast': this.highContrast,
      });
    } on NativePlatformException catch (exception) {
      error = exception.code;
    }
    if (_disposed || change != _changes) return;
    errorCode = error;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
