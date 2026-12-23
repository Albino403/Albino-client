final class Caption {
  const Caption({
    required this.text,
    required this.translatedText,
    required this.isFinal,
  });

  final String text;

  /// 아직 인식 중이거나 번역하지 못했으면 null이다. 이때는 원문을 보여준다.
  final String? translatedText;

  /// 문장이 끝나 더 바뀌지 않는지 여부.
  final bool isFinal;
}
