import 'package:albino_client/features/glossary/domain/glossary_term.dart';

enum SourceLanguage {
  automatic('auto', '자동 감지'),
  english('en', '영어'),
  japanese('ja', '일본어');

  const SourceLanguage(this.code, this.label);

  final String code;
  final String label;
}

enum TargetLanguage {
  korean('ko');

  const TargetLanguage(this.code);

  final String code;
}

/// 번역문의 말투를 정하는 분야. (TRN-06)
enum TranslationField {
  general('일반'),
  game('게임'),
  education('교육');

  const TranslationField(this.label);

  final String label;

  /// 서버의 `mode` 값.
  String get code => name;
}

final class TranslationOptions {
  const TranslationOptions({
    this.source = SourceLanguage.english,
    this.target = TargetLanguage.korean,
    this.field = TranslationField.general,
    this.glossary = const [],
  });

  /// 자동 감지는 서버가 문장마다 언어를 판별한다.
  final SourceLanguage source;
  final TargetLanguage target;
  final TranslationField field;

  /// 꼭 지킬 용어. (TRN-08)
  final List<GlossaryTerm> glossary;
}
