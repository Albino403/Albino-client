import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/overlay/overlay_offset.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/overlay/unsupported_screen.dart';
import 'package:flutter/foundation.dart';

/// Mirrors the main engine's session. It never starts an overlay or a session.
final class ControlPopupController extends ChangeNotifier {
  ControlPopupController({NativeChannel? channel})
    : _channel = channel ?? NativeChannel() {
    _channel.setEventHandler((method, value) async {
      if (method == 'controlWindow.state') _apply(value);
    });
  }

  final NativeChannel _channel;
  TranslationState state = TranslationState.idle;
  bool original = false;
  bool busy = false;
  bool ready = false;
  bool collapsed = false;
  String? target;
  bool minimized = false;
  UnsupportedScreen? unsupported;
  bool retrying = false;
  bool speech = false;

  /// The translated languages, for example '영어 → 한국어'.
  String languages = '';
  bool sending = false;
  String? errorCode;
  int _revision = -1;
  bool _disposed = false;

  void _apply(Object? value) {
    if (_disposed) return;
    if (value is! Map ||
        value['revision'] is! int ||
        value['busy'] is! bool ||
        value['original'] is! bool ||
        value['target'] is! String? ||
        value['minimized'] is! bool? ||
        value['unsupported'] is! String? ||
        value['retrying'] is! bool? ||
        value['speech'] is! bool? ||
        value['languages'] is! String?) {
      errorCode = 'invalid_control_state';
      notifyListeners();
      return;
    }
    final states = TranslationState.values.where(
      (s) => s.name == value['state'],
    );
    if (states.isEmpty) {
      errorCode = 'invalid_control_state';
      notifyListeners();
      return;
    }
    final revision = value['revision'] as int;
    if (revision < _revision) return;
    _revision = revision;
    state = states.first;
    original = value['original'] as bool;
    busy = value['busy'] as bool;
    target = value['target'] as String?;
    minimized = value['minimized'] as bool? ?? false;
    unsupported = UnsupportedScreen.values
        .asNameMap()[value['unsupported'] as String?];
    retrying = value['retrying'] as bool? ?? false;
    speech = value['speech'] as bool? ?? false;
    languages = value['languages'] as String? ?? '';
    ready = true;
    errorCode = null;
    notifyListeners();
  }

  Future<void> load() async {
    try {
      _apply(await _channel.invoke<Object?>('controlWindow.snapshot'));
    } on NativePlatformException catch (error) {
      if (!_disposed) {
        errorCode = error.code;
        notifyListeners();
      }
    }
  }

  Future<void> command(String command) async {
    if (_disposed || sending || !ready) return;
    if (!const [
          'pauseToggle',
          'original',
          'speech',
          'stop',
          'windowClosed',
        ].contains(command) &&
        OverlayMove.fromCommand(command) == null) {
      return;
    }
    sending = true;
    notifyListeners();
    try {
      await _channel.invoke<void>('controlWindow.command', command);
    } on NativePlatformException catch (error) {
      errorCode = error.code;
    } finally {
      sending = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Resizes the native window first so the layout never overflows it.
  Future<void> setCollapsed(bool value) async {
    try {
      await _channel.invoke<void>('controlWindow.collapse', value);
      collapsed = value;
    } on NativePlatformException catch (error) {
      errorCode = error.code;
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> drag() async {
    try {
      await _channel.invoke<void>('controlWindow.drag');
    } on NativePlatformException {
      // Drag failure leaves all controls usable.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _channel.setEventHandler(null);
    super.dispose();
  }
}
