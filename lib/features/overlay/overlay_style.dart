import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:flutter/foundation.dart';

enum OverlayTextSize {
  normal('보통', 1),
  large('크게', 1.4),
  extraLarge('아주 크게', 1.8);

  const OverlayTextSize(this.label, this.scale);

  final String label;

  /// Relative to the size that fits the original text box.
  final double scale;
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
