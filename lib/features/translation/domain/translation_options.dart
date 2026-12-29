import 'package:albino_client/features/glossary/domain/glossary_term.dart';

/// 화면 번역의 원본 언어. 서버 OCR 이 읽는 언어 중 자주 쓰는 것만 둔다.
/// (Albino-server#131: 자동 감지는 영어·일본어·중국어·라틴 문자 언어를 모두 번역한다.)
enum SourceLanguage {
  automatic('auto', '자동 감지'),
  english('en', '영어'),
  japanese('ja', '일본어'),
  chinese('zh', '중국어'),
  // 번역 언어가 일본어일 때만 읽힌다 (Albino-server#139: 한국어 인식 모델)
  korean('ko', '한국어'),
  french('fr', '프랑스어'),
  german('de', '독일어'),
  spanish('es', '스페인어'),
  italian('it', '이탈리아어'),
  portuguese('pt', '포르투갈어');

  const SourceLanguage(this.code, this.label);

  final String code;
  final String label;
}

/// 번역 결과 언어. 일본 관람객 시연용으로 일본어를 더했다 (#136).
enum TargetLanguage {
  korean('ko', '한국어'),
  japanese('ja', '일본어');

  const TargetLanguage(this.code, this.label);

  final String code;
  final String label;

  /// Used when this one is chosen as the original language.
  TargetLanguage get other => this == korean ? japanese : korean;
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
