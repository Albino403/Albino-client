/// 원문에 [source]가 나오면 [target]으로 번역하게 하는 용어. (TRN-08)
final class GlossaryTerm {
  const GlossaryTerm({required this.source, required this.target});

  static GlossaryTerm? tryParse(Object? json) => switch (json) {
    {'source': final String source, 'target': final String target} =>
      GlossaryTerm(source: source, target: target),
    _ => null,
  };

  /// 서버가 받는 한 단어의 길이.
  static const maxLength = 100;

  final String source;
  final String target;

  /// 파일과 서버 요청이 같은 형식을 쓴다.
  Map<String, String> toJson() => {'source': source, 'target': target};
}
