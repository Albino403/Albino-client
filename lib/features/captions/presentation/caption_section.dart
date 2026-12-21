import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/features/captions/domain/caption.dart';
import 'package:albino_client/features/captions/presentation/caption_controller.dart';
import 'package:albino_client/features/capture/presentation/error_message.dart';
import 'package:flutter/material.dart';

/// 최근 자막과 소리 오류. 자막 오버레이는 파트 B에서 그린다.
class CaptionSection extends StatelessWidget {
  const CaptionSection({required this.captions, super.key});

  static const _visibleFinals = 3;

  final CaptionController captions;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: captions,
      builder: (context, _) {
        final finals = captions.finals;
        final error = captions.error;
        final visible = [
          ...finals.skip(
            finals.length > _visibleFinals ? finals.length - _visibleFinals : 0,
          ),
          ?captions.partial,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Text('영상 자막', style: textTheme.labelSmall),
            if (error != null) ...[
              Text(
                errorMessageFor(error),
                style: textTheme.bodyMedium?.copyWith(color: AppColors.danger),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: captions.resume,
                  child: const Text('자막 다시 시도'),
                ),
              ),
            ] else if (visible.isEmpty)
              Text(
                captions.status == CaptionStatus.paused
                    ? '자막을 잠시 멈췄어요.'
                    : '소리를 듣고 있어요.',
                style: textTheme.bodyMedium,
              ),
            for (final caption in visible) _CaptionTile(caption: caption),
          ],
        );
      },
    );
  }
}

class _CaptionTile extends StatelessWidget {
  const _CaptionTile({required this.caption});

  final Caption caption;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final translatedText = caption.translatedText;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.backgroundSubtle,
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(caption.text, style: textTheme.bodySmall),
          if (translatedText != null)
            Text(translatedText, style: textTheme.labelMedium),
        ],
      ),
    );
  }
}
