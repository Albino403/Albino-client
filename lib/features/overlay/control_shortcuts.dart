import 'dart:async';

import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:flutter/foundation.dart';

/// Windows virtual-key codes and RegisterHotKey modifier flags.
final class ShortcutBinding {
  const ShortcutBinding(this.command, this.key, this.modifiers);
  final String command;
  final int key, modifiers;
  Map<String, Object> toMap() => {
    'command': command,
    'key': key,
    'modifiers': modifiers,
  };
}

const defaultShortcuts = [
  ShortcutBinding('pauseToggle', 0x50, 3), // Ctrl+Alt+P
  ShortcutBinding('original', 0x4f, 3), // Ctrl+Alt+O
  ShortcutBinding('visibility', 0x48, 3), // Ctrl+Alt+H
  ShortcutBinding('stop', 0x51, 3), // Ctrl+Alt+Q
];

/// Owns incoming native control commands on the existing channel.
final class ControlShortcuts extends ChangeNotifier {
  ControlShortcuts({
    required this.onCommand,
    this.bindings = defaultShortcuts,
  }) {
    _native.setEventHandler(_handleEvent);
  }

  final Future<void> Function(String) onCommand;
  final List<ShortcutBinding> bindings;
  final _native = NativeChannel();
  bool enabled = false;
  String? errorCode;
  bool _disposed = false;
  bool _busy = false;

  Future<void> _handleEvent(String method, Object? arguments) async {
    if (method == 'control.command' && arguments is String && !_disposed) {
      await onCommand(arguments);
    }
  }

  Future<void> setEnabled(bool value) async {
    if (_busy || _disposed || enabled == value) return;
    _busy = true;
    try {
      if (value) {
        await _native.invoke<void>(
          'hotkey.register',
          bindings.map((b) => b.toMap()).toList(),
        );
      } else {
        await _native.invoke<void>('hotkey.unregister');
      }
      enabled = value;
      errorCode = null;
    } on NativePlatformException catch (error) {
      errorCode = error.code;
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _unregister() async {
    try {
      await _native.invoke<void>('hotkey.unregister');
    } on NativePlatformException {
      // The native owner also unregisters on application shutdown.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _native.setEventHandler(null);
    if (enabled || _busy) unawaited(_unregister());
    super.dispose();
  }
}
