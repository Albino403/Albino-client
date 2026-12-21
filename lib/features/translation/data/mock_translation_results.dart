import 'package:albino_client/features/translation/domain/screen_translation.dart';
import 'package:albino_client/features/translation/domain/translation_result.dart';

const _scenes = [
  [
    TranslatedItem(
      text: 'ITEM SHOP',
      translatedText: '아이템 상점',
      box: TextBox(x: 115, y: 160, width: 220, height: 52),
      confidence: 0.98,
    ),
    TranslatedItem(
      text: 'Find the village',
      translatedText: '마을 찾기',
      box: TextBox(x: 650, y: 40, width: 190, height: 30),
      confidence: 0.95,
    ),
  ],
  [
    TranslatedItem(
      text: 'Welcome, adventurer!',
      translatedText: '환영합니다, 모험가님!',
      box: TextBox(x: 60, y: 588, width: 356, height: 38),
      confidence: 0.97,
    ),
  ],
  // 글자가 사라진 화면에서 오버레이가 비워지는지 확인하기 위한 장면.
  <TranslatedItem>[],
];

/// 서버와 캡처 없이 오버레이를 개발할 때 쓰는 고정 결과. 장면을 계속 반복한다.
///
/// 좌표는 1280×720 프레임 기준이다.
Stream<TranslationResult> mockTranslationResults({
  required CaptureInfo captureInfo,
  Duration interval = const Duration(seconds: 2),
}) async* {
  for (var frameId = 1; ; frameId++) {
    yield TranslationResult(
      frameId: frameId,
      items: _scenes[(frameId - 1) % _scenes.length],
      captureInfo: captureInfo,
    );
    await Future<void>.delayed(interval);
  }
}
