import 'package:albino_client/features/overlay/overlay_offset.dart';
import 'package:albino_client/features/overlay/overlay_style.dart';
import 'package:albino_client/features/settings/domain/translation_mode.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';

final class AppSettings {
  const AppSettings({
    this.mode = TranslationMode.screen,
    this.source = SourceLanguage.automatic,
    this.saveHistory = false,
    this.colors = const OverlayColors(),
    this.offset = const OverlayOffset(),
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
      colors: OverlayColors.fromJson(json['overlayColors']),
      offset: OverlayOffset.fromJson(json['overlayOffset']),
    );
  }

  final TranslationMode mode;
  final SourceLanguage source;

  /// 번역한 문장을 PC에 남기는 데 동의했는지 여부. (SET-10)
  final bool saveHistory;

  /// 번역 글자색, 배경색과 배경 불투명도. (SET-06, SET-07)
  final OverlayColors colors;

  /// 번역을 원문 위치에서 옮긴 거리. (OVL-09)
  final OverlayOffset offset;

  AppSettings copyWith({
    TranslationMode? mode,
    SourceLanguage? source,
    bool? saveHistory,
    OverlayColors? colors,
    OverlayOffset? offset,
  }) {
    return AppSettings(
      mode: mode ?? this.mode,
      source: source ?? this.source,
      saveHistory: saveHistory ?? this.saveHistory,
      colors: colors ?? this.colors,
      offset: offset ?? this.offset,
    );
  }

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    'sourceLanguage': source.code,
    'saveHistory': saveHistory,
    'overlayColors': colors.toJson(),
    'overlayOffset': offset.toJson(),
  };
}
