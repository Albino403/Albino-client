import 'package:albino_client/features/overlay/overlay_offset.dart';
import 'package:albino_client/features/overlay/overlay_style.dart';
import 'package:albino_client/features/settings/domain/translation_mode.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';

final class AppSettings {
  const AppSettings({
    this.mode = TranslationMode.screen,
    this.source = SourceLanguage.automatic,
    this.target = TargetLanguage.korean,
    this.field = TranslationField.general,
    this.saveHistory = false,
    this.colors = const OverlayColors(),
    this.dualCaptions = false,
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
      target: TargetLanguage.values.firstWhere(
        (language) => language.code == json['targetLanguage'],
        orElse: () => defaults.target,
      ),
      field: TranslationField.values.firstWhere(
        (field) => field.code == json['translationField'],
        orElse: () => defaults.field,
      ),
      saveHistory: json['saveHistory'] == true,
      colors: OverlayColors.fromJson(json['overlayColors']),
      dualCaptions: json['dualCaptions'] == true,
      offset: OverlayOffset.fromJson(json['overlayOffset']),
    );
  }

  final TranslationMode mode;
  final SourceLanguage source;

  /// 번역 결과 언어. (#136)
  final TargetLanguage target;

  /// 화면 번역의 분야. (TRN-06)
  final TranslationField field;

  /// 번역한 문장을 PC에 남기는 데 동의했는지 여부. (SET-10)
  final bool saveHistory;

  /// 번역 글자색, 배경색과 배경 불투명도. (SET-06, SET-07)
  final OverlayColors colors;

  /// 영상 자막에 원문도 함께 보여줄지 여부. (STT-05)
  final bool dualCaptions;

  /// 번역을 원문 위치에서 옮긴 거리. (OVL-09)
  final OverlayOffset offset;

  AppSettings copyWith({
    TranslationMode? mode,
    SourceLanguage? source,
    TargetLanguage? target,
    TranslationField? field,
    bool? saveHistory,
    OverlayColors? colors,
    bool? dualCaptions,
    OverlayOffset? offset,
  }) {
    return AppSettings(
      mode: mode ?? this.mode,
      source: source ?? this.source,
      target: target ?? this.target,
      field: field ?? this.field,
      saveHistory: saveHistory ?? this.saveHistory,
      colors: colors ?? this.colors,
      dualCaptions: dualCaptions ?? this.dualCaptions,
      offset: offset ?? this.offset,
    );
  }

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    'sourceLanguage': source.code,
    'targetLanguage': target.code,
    'translationField': field.code,
    'saveHistory': saveHistory,
    'overlayColors': colors.toJson(),
    'dualCaptions': dualCaptions,
    'overlayOffset': offset.toJson(),
  };
}
