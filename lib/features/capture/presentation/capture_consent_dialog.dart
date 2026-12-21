import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/shared/widgets/popup_card.dart';
import 'package:flutter/material.dart';

/// 캡처한 화면이 서버로 전송된다고 알리고 동의를 받는다. (SET-12)
Future<bool> askCaptureConsent(BuildContext context) async {
  final agreed = await showDialog<bool>(
    context: context,
    builder: (context) => const Center(child: _CaptureConsentCard()),
  );
  return agreed ?? false;
}

class _CaptureConsentCard extends StatelessWidget {
  const _CaptureConsentCard();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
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
          Text('번역하려면 화면을 서버로 보내야 해요', style: textTheme.titleMedium),
          Text(
            '선택한 화면이나 영역의 이미지를 서버로 보내 글자를 인식하고 번역해요. '
            '비밀번호나 개인 정보가 보이는 화면은 선택하지 마세요.',
            style: textTheme.bodyMedium?.copyWith(fontSize: 12),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.backgroundSubtle,
              borderRadius: BorderRadius.circular(AppRadius.medium),
            ),
            child: Text(
              '• 번역하는 동안에만 화면을 보내요\n'
              '• 보낸 이미지는 서버에 저장하지 않아요',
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
