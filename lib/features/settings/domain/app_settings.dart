import 'package:albino_client/features/translation/domain/translation_options.dart';

final class AppSettings {
  const AppSettings({
    this.source = SourceLanguage.english,
    this.saveHistory = false,
  });

  /// 알 수 없는 값은 기본값으로 바꾼다.
  factory AppSettings.fromJson(Object? json) {
    const defaults = AppSettings();
    if (json is! Map<String, Object?>) {
      return defaults;
    }
    return AppSettings(
      source: SourceLanguage.values.firstWhere(
        (language) => language.code == json['sourceLanguage'],
        orElse: () => defaults.source,
      ),
      saveHistory: json['saveHistory'] == true,
    );
  }

  final SourceLanguage source;

  /// 번역한 문장을 PC에 남기는 데 동의했는지 여부. (SET-10)
  final bool saveHistory;

  AppSettings copyWith({SourceLanguage? source, bool? saveHistory}) {
    return AppSettings(
      source: source ?? this.source,
      saveHistory: saveHistory ?? this.saveHistory,
    );
  }

  Map<String, Object?> toJson() => {
    'sourceLanguage': source.code,
    'saveHistory': saveHistory,
  };
}
