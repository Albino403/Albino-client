import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/features/settings/domain/translation_mode.dart';
import 'package:albino_client/shared/widgets/popup_card.dart';
import 'package:flutter/material.dart';

/// 화면이나 소리가 서버로 전송된다고 알리고 동의를 받는다. (SET-12)
Future<bool> askCaptureConsent(
  BuildContext context,
  TranslationMode mode,
) async {
  final agreed = await showDialog<bool>(
    context: context,
    builder: (context) => Center(child: _CaptureConsentCard(mode: mode)),
  );
  return agreed ?? false;
}

class _CaptureConsentCard extends StatelessWidget {
  const _CaptureConsentCard({required this.mode});

  final TranslationMode mode;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final subject = switch (mode) {
      TranslationMode.screen => '화면을',
      TranslationMode.audio => '소리를',
      TranslationMode.both => '화면과 소리를',
    };
    return Material(
      type: MaterialType.transparency,
      child: PopupCard(
        body: [
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: AppColors.warningSoft,
                shape: BoxShape.circle,
              ),
              child: const Text(
                '!',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.warning,
                ),
              ),
            ),
          ),
          Text('번역하려면 $subject 서버로 보내야 해요', style: textTheme.titleMedium),
          Text(
            [
              if (mode.usesScreen)
                '선택한 화면이나 영역의 이미지를 서버로 보내 글자를 인식하고 번역해요. '
                    '비밀번호나 개인 정보가 보이는 화면은 선택하지 마세요.',
              if (mode.usesAudio)
                '이 PC에서 나는 모든 소리를 서버로 보내 자막으로 바꿔요. '
                    '통화나 회의 중에는 사용하지 마세요.',
            ].join('\n\n'),
            style: textTheme.bodyMedium?.copyWith(fontSize: 12),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.backgroundSubtle,
              borderRadius: BorderRadius.circular(AppRadius.medium),
            ),
            child: Text(
              '• 번역하는 동안에만 $subject 보내요\n'
              '• 보낸 내용은 서버에 저장하지 않아요',
              style: textTheme.bodyMedium?.copyWith(fontSize: 12),
            ),
          ),
        ],
        footer: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('나중에'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('동의하고 계속'),
          ),
        ],
      ),
    );
  }
}
