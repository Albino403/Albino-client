import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/capture/domain/captured_frame.dart';
import 'package:albino_client/features/capture/domain/gray_image.dart';
import 'package:albino_client/features/translation/domain/screen_translation.dart';

/// 오버레이가 번역문을 화면에 배치하는 데 필요한 대상 정보.
final class CaptureInfo {
  const CaptureInfo({
    required this.targetHandle,
    required this.frameWidth,
    required this.frameHeight,
    required this.targetBounds,
    required this.dpi,
    this.region,
    this.gray,
  });

  factory CaptureInfo.fromFrame(CapturedFrame frame) {
    return CaptureInfo(
      targetHandle: frame.targetHandle,
      frameWidth: frame.frameWidth,
      frameHeight: frame.frameHeight,
      targetBounds: frame.targetBounds,
      dpi: frame.dpi,
      region: frame.region,
      gray: frame.gray,
    );
  }

  /// 창이면 HWND, 모니터면 HMONITOR 값이다.
  final int targetHandle;
  final int frameWidth;
  final int frameHeight;
  final ScreenRect targetBounds;
  final int dpi;

  /// 전체 프레임에서 번역한 영역.
  final ScreenRect? region;

  /// [region]을 축소한 이미지. 글자를 따라 번역을 옮길 때 비교한다.
  final GrayImage? gray;

  CaptureInfo withoutGray() => CaptureInfo(
    targetHandle: targetHandle,
    frameWidth: frameWidth,
    frameHeight: frameHeight,
    targetBounds: targetBounds,
    dpi: dpi,
    region: region,
  );
}

final class TranslatedItem {
  const TranslatedItem({
    required this.text,
    required this.translatedText,
    required this.box,
    required this.confidence,
    this.language,
    this.tilt,
  });

  final String text;
  final String translatedText;

  /// 번역 영역이 아니라 전체 캡처 프레임 기준 픽셀 좌표.
  final TextBox box;
  final double confidence;

  /// 서버가 판별한 원문 언어 코드. 판별하지 못했으면 null이거나 `und`다.
  final String? language;

  /// [box]와 같은 좌표의 기울어진 상자. 수평으로 그릴 글자면 null이다.
  final TextTilt? tilt;
}

/// 파트 A가 파트 B(오버레이)에 넘기는 번역 결과.
///
/// [items]가 비어 있으면 화면에 번역할 글자가 없으므로 오버레이를 비운다.
final class TranslationResult {
  const TranslationResult({
    required this.frameId,
    required this.items,
    required this.captureInfo,
  });

  /// 번역하지 못한 문장은 임의로 채우지 않고 제외해 원문이 보이게 한다.
  factory TranslationResult.fromTranslation(
    CapturedFrame frame,
    ScreenTranslation translation,
  ) {
    return TranslationResult(
      frameId: frame.frameId,
      captureInfo: CaptureInfo.fromFrame(frame),
      items: [
        for (final block in translation.blocks)
          if (block.translatedText case final translatedText?
              when translatedText.trim().isNotEmpty)
            TranslatedItem(
              text: block.text,
              translatedText: translatedText,
              box: block.box.shift(frame.region.x, frame.region.y),
              confidence: block.confidence,
              language: block.language,
              tilt: block.tilt?.shift(frame.region.x, frame.region.y),
            ),
      ],
    );
  }

  final int frameId;
  final List<TranslatedItem> items;
  final CaptureInfo captureInfo;

  /// 가장 많은 문장에서 판별된 원문 언어 코드. 없으면 null이다. (OCR-06)
  String? get detectedLanguage {
    final counts = <String, int>{};
    for (final item in items) {
      final language = item.language;
      if (language != null && language != 'und') {
        counts[language] = (counts[language] ?? 0) + 1;
      }
    }
    String? most;
    for (final MapEntry(key: language, value: count) in counts.entries) {
      if (most == null || count > counts[most]!) most = language;
    }
    return most;
  }

  /// 다시 쓸 때는 [forFrame]이 새 이미지를 넣으므로 저장할 때는 뺀다.
  TranslationResult withoutGray() => TranslationResult(
    frameId: frameId,
    items: items,
    captureInfo: captureInfo.withoutGray(),
  );

  TranslationResult forFrame(CapturedFrame frame) {
    return TranslationResult(
      frameId: frame.frameId,
      items: items,
      captureInfo: CaptureInfo.fromFrame(frame),
    );
  }
}
