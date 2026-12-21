/// 사용자가 동의했을 때만 저장하는 번역 한 문장. 이미지는 저장하지 않는다.
final class HistoryEntry {
  const HistoryEntry({
    required this.text,
    required this.translatedText,
    required this.translatedAt,
  });

  static HistoryEntry? tryParse(Object? json) {
    if (json case {
      'text': final String text,
      'translatedText': final String translatedText,
      'translatedAt': final String translatedAt,
    }) {
      final time = DateTime.tryParse(translatedAt);
      if (time != null) {
        return HistoryEntry(
          text: text,
          translatedText: translatedText,
          translatedAt: time,
        );
      }
    }
    return null;
  }

  final String text;
  final String translatedText;
  final DateTime translatedAt;

  Map<String, Object?> toJson() => {
    'text': text,
    'translatedText': translatedText,
    'translatedAt': translatedAt.toUtc().toIso8601String(),
  };
}
