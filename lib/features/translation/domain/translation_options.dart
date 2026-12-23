enum SourceLanguage {
  english('en'),
  automatic('auto');

  const SourceLanguage(this.code);

  final String code;
}

enum TargetLanguage {
  korean('ko');

  const TargetLanguage(this.code);

  final String code;
}

final class TranslationOptions {
  const TranslationOptions({
    this.source = SourceLanguage.english,
    this.target = TargetLanguage.korean,
  });

  /// 자동 감지는 서버가 문장마다 언어를 판별한다.
  final SourceLanguage source;
  final TargetLanguage target;
}
