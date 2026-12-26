import 'package:albino_client/core/platform/platform_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('names the system and its modifier keys', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(PlatformText.system, 'Windows');
    expect(PlatformText.shortcut('P'), 'Ctrl + Alt + P');
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(PlatformText.system, 'macOS');
    expect(PlatformText.shortcut('P'), 'Control + Option + P');
  });
}
