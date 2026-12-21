/// 무엇을 번역할지 정한다. (SET-01)
enum TranslationMode {
  screen('화면 글자'),
  audio('영상 자막'),
  both('둘 다');

  const TranslationMode(this.label);

  final String label;

  bool get usesScreen => this != TranslationMode.audio;
  bool get usesAudio => this != TranslationMode.screen;
}
