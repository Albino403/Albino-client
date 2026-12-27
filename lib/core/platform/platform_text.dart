import 'package:flutter/foundation.dart';

/// Words that differ between the supported operating systems.
abstract final class PlatformText {
  static bool get isMacOS => defaultTargetPlatform == TargetPlatform.macOS;

  static String get system => isMacOS ? 'macOS' : 'Windows';

  /// The global shortcut that ends with [key].
  static String shortcut(String key) =>
      isMacOS ? 'Control + Option + $key' : 'Ctrl + Alt + $key';
}
