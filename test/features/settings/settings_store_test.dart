import 'dart:io';

import 'package:albino_client/features/settings/data/settings_store.dart';
import 'package:albino_client/features/settings/domain/app_settings.dart';
import 'package:albino_client/features/settings/domain/translation_mode.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('albino_settings_');
  });
  tearDown(() => directory.delete(recursive: true));

  test('restores saved settings', () async {
    await SettingsStore(directory).save(
      const AppSettings(
        mode: TranslationMode.both,
        source: SourceLanguage.automatic,
        saveHistory: true,
      ),
    );
    final settings = await SettingsStore(directory).load();
    expect(settings.mode, TranslationMode.both);
    expect(settings.source, SourceLanguage.automatic);
    expect(settings.saveHistory, isTrue);
  });

  test('uses defaults for missing or unknown values', () async {
    expect((await SettingsStore(directory).load()).saveHistory, isFalse);
    await File(
      '${directory.path}/settings.json',
    ).writeAsString('{"sourceLanguage":"xx","saveHistory":"yes"}');
    final settings = await SettingsStore(directory).load();
    expect(settings.source, SourceLanguage.english);
    expect(settings.saveHistory, isFalse);
  });
}
