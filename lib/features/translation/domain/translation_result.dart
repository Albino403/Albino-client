import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/capture/domain/captured_frame.dart';
import 'package:albino_client/features/translation/domain/screen_translation.dart';

/// 오버레이가 번역문을 화면에 배치하는 데 필요한 대상 정보.
final class CaptureInfo {
  const CaptureInfo({
    required this.targetHandle,
    required this.frameWidth,
    required this.frameHeight,
    required this.targetBounds,
    required this.dpi,
  });

  factory CaptureInfo.fromFrame(CapturedFrame frame) {
    return CaptureInfo(
      targetHandle: frame.targetHandle,
      frameWidth: frame.frameWidth,
      frameHeight: frame.frameHeight,
      targetBounds: frame.targetBounds,
      dpi: frame.dpi,
    );
  }

  /// 창이면 HWND, 모니터면 HMONITOR 값이다.
  final int targetHandle;
  final int frameWidth;
  final int frameHeight;
  final ScreenRect targetBounds;
  final int dpi;
}

final class TranslatedItem {
  const TranslatedItem({
    required this.text,
    required this.translatedText,
    required this.box,
    required this.confidence,
  });

  final String text;
  final String translatedText;

  /// 번역 영역이 아니라 전체 캡처 프레임 기준 픽셀 좌표.
  final TextBox box;
  final double confidence;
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
            ),
      ],
    );
  }

  final int frameId;
  final List<TranslatedItem> items;
  final CaptureInfo captureInfo;

  TranslationResult forFrame(CapturedFrame frame) {
    return TranslationResult(
      frameId: frame.frameId,
      items: items,
      captureInfo: CaptureInfo.fromFrame(frame),
    );
  }
}
