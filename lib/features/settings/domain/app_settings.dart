import 'package:albino_client/features/settings/domain/translation_mode.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';

final class AppSettings {
  const AppSettings({
    this.mode = TranslationMode.screen,
    this.source = SourceLanguage.automatic,
    this.saveHistory = false,
  });

  /// 알 수 없는 값은 기본값으로 바꾼다.
  factory AppSettings.fromJson(Object? json) {
    const defaults = AppSettings();
    if (json is! Map<String, Object?>) {
      return defaults;
    }
    return AppSettings(
      mode: TranslationMode.values.firstWhere(
        (mode) => mode.name == json['mode'],
        orElse: () => defaults.mode,
      ),
      source: SourceLanguage.values.firstWhere(
        (language) => language.code == json['sourceLanguage'],
        orElse: () => defaults.source,
      ),
      saveHistory: json['saveHistory'] == true,
    );
  }

  final TranslationMode mode;
  final SourceLanguage source;

  /// 번역한 문장을 PC에 남기는 데 동의했는지 여부. (SET-10)
  final bool saveHistory;

  AppSettings copyWith({
    TranslationMode? mode,
    SourceLanguage? source,
    bool? saveHistory,
  }) {
    return AppSettings(
      mode: mode ?? this.mode,
      source: source ?? this.source,
      saveHistory: saveHistory ?? this.saveHistory,
    );
  }

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    'sourceLanguage': source.code,
    'saveHistory': saveHistory,
  };
}
