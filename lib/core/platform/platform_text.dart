import 'package:flutter/foundation.dart';

/// Words that differ between the supported operating systems.
abstract final class PlatformText {
  static bool get isMacOS => defaultTargetPlatform == TargetPlatform.macOS;

  static String get system => isMacOS ? 'macOS' : 'Windows';

  /// Where the user allows capturing the screen and its sound.
  static const macCapturePermission =
      '시스템 설정의 개인정보 보호 및 보안 > 화면 및 시스템 오디오 녹음에서 Albino를 켠 뒤 앱을 다시 실행해 주세요.';

  /// The global shortcut that ends with [key].
  static String shortcut(String key) =>
      isMacOS ? 'Control + Option + $key' : 'Ctrl + Alt + $key';
}
