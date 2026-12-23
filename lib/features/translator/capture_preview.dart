import 'package:albino_client/features/capture/domain/captured_frame.dart';
import 'package:albino_client/features/translation/domain/translation_result.dart';
import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:flutter/material.dart';

/// The latest translated part of the captured window with its translations.
class CapturePreview extends StatelessWidget {
  const CapturePreview({
    required this.size,
    required this.frame,
    required this.result,
    required this.showOriginal,
    super.key,
  });

  final Size size;
  final CapturedFrame? frame;
  final TranslationResult? result;
  final bool showOriginal;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: size,
    child: ColoredBox(
      color: DesktopColors.subtle,
      child: Center(
        child: switch (frame) {
          null => const Text(
            '번역 결과를 기다리고 있어요.',
            style: TextStyle(fontSize: 12, color: DesktopColors.textSecondary),
          ),
          final frame => _scene(frame),
        },
      ),
    ),
  );

  Widget _scene(CapturedFrame frame) {
    final region = frame.region;
    final source = Size(region.width.toDouble(), region.height.toDouble());
    final fitted = applyBoxFit(BoxFit.contain, source, size).destination;
    final scale = fitted.width / source.width;
    return SizedBox.fromSize(
      size: fitted,
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.memory(
              frame.imageBytes,
              fit: BoxFit.fill,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
            if (!showOriginal)
              for (final item in result?.items ?? const <TranslatedItem>[])
                // Boxes use the whole frame; the image starts at the region.
                Positioned(
                  left: (item.box.x - region.x) * scale,
                  top: (item.box.y - region.y) * scale,
                  width: item.box.width * scale,
                  height: item.box.height * scale,
                  child: ColoredBox(
                    color: const Color(0xf5111a2b),
                    child: FittedBox(
                      child: Text(
                        item.translatedText,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
