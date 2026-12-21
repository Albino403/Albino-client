import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/shared/widgets/popup_card.dart';
import 'package:flutter/material.dart';

/// 서비스 소개와 번역 시작. (PAGE-01)
class HomeScreen extends StatelessWidget {
  const HomeScreen({required this.onStart, this.onOpenOverlayPoc, super.key});

  final VoidCallback onStart;

  /// 파트 B 오버레이 검증 화면. 개발 환경에서만 전달한다.
  final VoidCallback? onOpenOverlayPoc;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final onOpenOverlayPoc = this.onOpenOverlayPoc;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: PopupCard(
            body: [
              Text(
                '화면 속 외국어를 원래 자리에서 한국어로 바꿔 보여드려요.',
                style: textTheme.bodyMedium,
              ),
              const _LanguageField(label: '원본 언어', value: '영어'),
              const _LanguageField(label: '대상 언어', value: '한국어'),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.backgroundSubtle,
                  borderRadius: BorderRadius.circular(AppRadius.small),
                ),
                child: Text(
                  '선택한 화면만 서버에서 잠깐 분석하고 저장하지 않아요.',
                  style: textTheme.bodySmall,
                ),
              ),
            ],
            footer: [
              if (onOpenOverlayPoc != null)
                TextButton(
                  onPressed: onOpenOverlayPoc,
                  child: const Text('오버레이 PoC'),
                ),
              FilledButton(onPressed: onStart, child: const Text('번역 시작')),
            ],
          ),
        ),
      ),
    );
  }
}

class _LanguageField extends StatelessWidget {
  const _LanguageField({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text(label, style: textTheme.labelSmall),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.borderStrong),
            borderRadius: BorderRadius.circular(AppRadius.small),
          ),
          child: Text(
            value,
            style: textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary),
          ),
        ),
      ],
    );
  }
}
