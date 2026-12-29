import 'dart:io';

import 'package:albino_client/features/overlay/overlay_offset.dart';
import 'package:albino_client/features/overlay/overlay_style.dart';
import 'package:albino_client/features/settings/data/settings_store.dart';
import 'package:albino_client/features/settings/domain/app_settings.dart';
import 'package:albino_client/features/settings/domain/translation_mode.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:flutter/painting.dart';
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
        source: SourceLanguage.english,
        target: TargetLanguage.japanese,
        field: TranslationField.game,
        saveHistory: true,
        dualCaptions: true,
        colors: OverlayColors(
          text: Color(0xffff0000),
          background: Color(0xff00ff00),
          opacity: 0.5,
        ),
        offset: OverlayOffset(3, -50),
      ),
    );
    final settings = await SettingsStore(directory).load();
    expect(settings.mode, TranslationMode.both);
    expect(settings.source, SourceLanguage.english);
    expect(settings.target, TargetLanguage.japanese);
    expect(settings.field, TranslationField.game);
    expect(settings.saveHistory, isTrue);
    expect(settings.dualCaptions, isTrue);
    expect(settings.offset, const OverlayOffset(3, -50));
    expect(settings.colors.toJson(), {
      'textColor': 0xff0000,
      'backgroundColor': 0x00ff00,
      'backgroundOpacity': 0.5,
    });
  });

  test('restores the target language', () async {
    await SettingsStore(
      directory,
    ).save(const AppSettings(target: TargetLanguage.japanese));
    expect(
      (await SettingsStore(directory).load()).target,
      TargetLanguage.japanese,
    );
    await File(
      '${directory.path}/settings.json',
    ).writeAsString('{"targetLanguage":"xx"}');
    expect(
      (await SettingsStore(directory).load()).target,
      TargetLanguage.korean,
    );
  });

  test('restores every source language', () async {
    for (final source in SourceLanguage.values) {
      await SettingsStore(directory).save(AppSettings(source: source));
      final settings = await SettingsStore(directory).load();
      expect(settings.source, source, reason: source.code);
    }
  });

  test('uses defaults for missing or unknown values', () async {
    expect((await SettingsStore(directory).load()).saveHistory, isFalse);
    await File('${directory.path}/settings.json').writeAsString(
      '{"sourceLanguage":"xx","targetLanguage":"xx","translationField":"medical",'
      '"saveHistory":"yes","overlayColors":'
      '{"textColor":-1,"backgroundColor":"red","backgroundOpacity":2},'
      '"overlayOffset":{"x":51,"y":"1"}}',
    );
    final settings = await SettingsStore(directory).load();
    expect(settings.source, SourceLanguage.automatic);
    expect(settings.target, TargetLanguage.korean);
    expect(settings.field, TranslationField.general);
    expect(settings.saveHistory, isFalse);
    expect(settings.dualCaptions, isFalse);
    expect(settings.colors, const OverlayColors());
    expect(settings.offset, const OverlayOffset());
  });
}
