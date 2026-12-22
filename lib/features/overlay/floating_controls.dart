import 'dart:async';

import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:flutter/foundation.dart';

/// Owns the native control window. The overlay remains input-transparent.
final class FloatingControls extends ChangeNotifier {
  FloatingControls(this.session, {NativeChannel? channel})
    : _native = channel ?? NativeChannel() {
    session.addListener(_sessionChanged);
  }

  final TranslationSession session;
  final NativeChannel _native;
  int _revision = 0;
  bool visible = false;
  String? errorCode;
  bool _disposed = false;
  bool _busy = false;

  void _sessionChanged() {
    if (visible) unawaited(_update());
  }

  Future<void> _sync() => _native.invoke<void>('controlWindow.sync', {
    'revision': ++_revision,
    'state': session.state.name,
    'original': session.original,
    'busy': session.busy,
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
    if (_busy || _disposed || visible == value) return;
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
    } on NativePlatformException catch (error) {
      errorCode = error.code;
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  void windowClosed() {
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
    if (visible || _busy) unawaited(_hide());
    super.dispose();
  }
}
