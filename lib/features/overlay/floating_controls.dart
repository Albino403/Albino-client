import 'dart:async';

import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/overlay/unsupported_screen.dart';
import 'package:albino_client/features/speech/speech_reader.dart';
import 'package:flutter/foundation.dart';

/// Owns the native control window. The overlay remains input-transparent.
final class FloatingControls extends ChangeNotifier {
  FloatingControls(this.session, {NativeChannel? channel, SpeechReader? speech})
    : _native = channel ?? NativeChannel(),
      _speech = speech ?? SpeechReader.shared {
    _speechOn = _speech.isOn;
    session.addListener(_sessionChanged);
    _speech.addListener(_speechChanged);
  }

  final TranslationSession session;
  final NativeChannel _native;
  final SpeechReader _speech;
  bool _speechOn = false;
  int _revision = 0;
  bool visible = false;

  /// Name of the chosen window, shown in the control window.
  String? target;

  /// The translated languages, shown in the control window.
  String get languages => _languages;
  String _languages = '';
  set languages(String value) {
    if (_languages == value) return;
    _languages = value;
    _sessionChanged();
  }

  /// Whether the chosen window is minimized, shown in the control window.
  bool get minimized => _minimized;
  bool _minimized = false;
  set minimized(bool value) {
    if (_minimized == value) return;
    _minimized = value;
    _sessionChanged();
  }

  /// Why the translation may show nothing, shown in the control window.
  UnsupportedScreen? get unsupported => _unsupported;
  UnsupportedScreen? _unsupported;
  set unsupported(UnsupportedScreen? value) {
    if (_unsupported == value) return;
    _unsupported = value;
    _sessionChanged();
  }

  /// Whether a failed request is being sent again, shown in the control window.
  bool get retrying => _retrying;
  bool _retrying = false;
  set retrying(bool value) {
    if (_retrying == value) return;
    _retrying = value;
    _sessionChanged();
  }

  String? errorCode;
  bool _disposed = false;
  bool _busy = false;
  bool? _pendingVisibility;
  bool _changedWhileShowing = false;

  void _sessionChanged() {
    if (_busy && !visible) _changedWhileShowing = true;
    if (visible) unawaited(_update());
  }

  /// The reader also reports every sentence, which the window does not show.
  void _speechChanged() {
    if (_speechOn == _speech.isOn) return;
    _speechOn = _speech.isOn;
    _sessionChanged();
  }

  Future<void> _sync() => _native.invoke<void>('controlWindow.sync', {
    'revision': ++_revision,
    'state': session.state.name,
    'original': session.original,
    'busy': session.busy,
    'target': target,
    'minimized': _minimized,
    'unsupported': _unsupported?.name,
    'retrying': _retrying,
    'speech': _speechOn,
    'languages': _languages,
  });

  Future<void> _update() async {
    try {
      await _native.invoke<void>('controlWindow.update', session.state.name);
      await _sync();
    } on NativePlatformException catch (error) {
      errorCode = error.code;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> setVisible(bool value) async {
    if (_disposed) return;
    if (_busy) {
      _pendingVisibility = value;
      return;
    }
    if (visible == value) return;
    _busy = true;
    try {
      if (value) {
        await _native.invoke<void>('controlWindow.update', session.state.name);
        await _sync();
      }
      await _native.invoke<void>(
        value ? 'controlWindow.show' : 'controlWindow.hide',
      );
      visible = value;
      errorCode = null;
      if (value && !_disposed && _changedWhileShowing) {
        _changedWhileShowing = false;
        await _update();
      }
    } on NativePlatformException catch (error) {
      errorCode = error.code;
    } finally {
      _busy = false;
      final pending = _pendingVisibility;
      _pendingVisibility = null;
      if (_disposed) {
        if (visible) unawaited(_hide());
      } else if (pending != null && pending != visible) {
        await setVisible(pending);
      }
      if (!_disposed) notifyListeners();
    }
  }

  void windowClosed() {
    if (_busy) _pendingVisibility = false;
    visible = false;
    if (!_disposed) notifyListeners();
  }

  Future<void> _hide() async {
    try {
      await _native.invoke<void>('controlWindow.hide');
    } on NativePlatformException {
      // Native ownership also closes the window at application shutdown.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    session.removeListener(_sessionChanged);
    _speech.removeListener(_speechChanged);
    if (visible || _busy) unawaited(_hide());
    super.dispose();
  }
}
