import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('source languages have distinct codes and names', () {
    // 화면은 이름으로 언어를 찾고, 설정 파일은 코드로 저장한다.
    final codes = SourceLanguage.values.map((language) => language.code);
    final labels = SourceLanguage.values.map((language) => language.label);
    expect(codes.toSet(), hasLength(SourceLanguage.values.length));
    expect(labels.toSet(), hasLength(SourceLanguage.values.length));
  });

  test('offers the languages that the server reads', () {
    // Albino-server#131: 서버 OCR 이 읽고 DeepL 이 번역하는 언어
    expect(SourceLanguage.values.map((language) => language.code), [
      'auto',
      'en',
      'ja',
      'zh',
      'ko',
      'fr',
      'de',
      'es',
      'it',
      'pt',
    ]);
  });
}
