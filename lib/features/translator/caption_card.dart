import 'package:albino_client/features/captions/presentation/caption_controller.dart';
import 'package:albino_client/features/captions/presentation/video_captions.dart';
import 'package:albino_client/features/capture/presentation/error_message.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:flutter/material.dart';

/// Captions of the PC sound inside the app. A sound failure is shown only
/// here, because screen translation goes on without it. (ERR-06)
class CaptionCard extends StatelessWidget {
  const CaptionCard({
    required this.captions,
    required this.video,
    required this.state,
    super.key,
  });

  static const _maxShown = 5;

  final CaptionController captions;

  /// The same captions over the video.
  final VideoCaptions video;

  /// State of the translation session that the captions follow.
  final TranslationState state;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([captions, video]),
    builder: (context, _) {
      final paused = state == TranslationState.paused;
      final active = paused || state == TranslationState.running;
      final finals = captions.finals;
      final error = captions.error;
      final shown = [
        ...finals.skip(
          finals.length > _maxShown ? finals.length - _maxShown : 0,
        ),
        ?captions.partial,
      ];
      return DesktopCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '영상 자막',
              style: TextStyle(
                fontSize: 16,
                height: 23 / 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            if (!active)
              const _Note('번역을 시작하면 PC에서 나는 영어 음성이 자막으로 표시됩니다.')
            else if (paused)
              // Retrying now would listen while the session is paused.
              const _Note('자막을 잠시 멈췄어요.')
            else if (error != null) ...[
              Text(
                errorMessageFor(error),
                style: const TextStyle(
                  fontSize: 13,
                  color: DesktopColors.danger,
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: DesktopSecondaryButton(
                  label: '자막 다시 시도',
                  onPressed: captions.resume,
                ),
              ),
            ] else if (shown.isEmpty)
              const _Note('소리를 듣고 있어요.'),
            if (active && !paused && error == null)
              if (!video.visible)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: _Note('영상 위 자막을 숨겼어요. Ctrl + Alt + H로 다시 볼 수 있어요.'),
                )
              else if (video.errorCode != null)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: _Note('영상 위에는 자막을 표시하지 못했어요. 여기에서 계속 볼 수 있어요.'),
                ),
            if (active)
              for (final caption in shown)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        caption.text,
                        style: const TextStyle(
                          fontSize: 12,
                          color: DesktopColors.textSecondary,
                        ),
                      ),
                      if (caption.translatedText case final translated?)
                        Text(
                          translated,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
          ],
        ),
      );
    },
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(fontSize: 12, color: DesktopColors.textSecondary),
  );
}
