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

  final SourceLanguage source;
  final TargetLanguage target;
}
