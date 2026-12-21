import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/core/theme/app_spacing.dart';
import 'package:albino_client/features/translation/domain/translation_result.dart';
import 'package:albino_client/features/translation/presentation/translation_controller.dart';
import 'package:albino_client/shared/widgets/popup_card.dart';
import 'package:flutter/material.dart';

/// 번역 상태와 시작·정지 제어. 오버레이 제어는 파트 B 화면에서 다룬다.
class TranslationPanel extends StatelessWidget {
  const TranslationPanel({
    required this.controller,
    required this.targetTitle,
    required this.errorMessage,
    required this.onPause,
    required this.onResume,
    required this.onChangeTarget,
    required this.onStop,
    this.captionSection,
    super.key,
  });

  final TranslationController controller;
  final String targetTitle;
  final String? errorMessage;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onChangeTarget;
  final VoidCallback onStop;

  /// 영상 자막을 함께 번역할 때 아래에 붙인다.
  final Widget? captionSection;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final latency = controller.averageLatency;
    final errorMessage = this.errorMessage;
    final items = controller.result?.items ?? const <TranslatedItem>[];
    final isRunning = controller.status == TranslationStatus.running;

    return PopupCard(
      body: [
        Row(
          children: [
            _StatusBadge(status: controller.status),
            const SizedBox(width: AppSpacing.small),
            Expanded(
              child: Text(
                targetTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelMedium,
              ),
            ),
            TextButton(onPressed: onChangeTarget, child: const Text('대상 변경')),
          ],
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.backgroundSubtle,
            borderRadius: BorderRadius.circular(AppRadius.medium),
          ),
          child: Row(
            children: [
              _Statistic(
                value: '${controller.translatedCount}',
                label: '번역된 문장',
              ),
              _Statistic(
                value: latency == null
                    ? '-'
                    : '${(latency.inMilliseconds / 1000).toStringAsFixed(1)}초',
                label: '평균 지연',
              ),
              _Statistic(value: '${controller.reusedCount}', label: '캐시 재사용'),
            ],
          ),
        ),
        if (errorMessage != null)
          Text(
            errorMessage,
            style: textTheme.bodyMedium?.copyWith(color: AppColors.danger),
          ),
        if (items.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Text('방금 번역한 문장', style: textTheme.labelSmall),
              for (final item in items.take(3)) _RecentItem(item: item),
            ],
          ),
        ?captionSection,
      ],
      footer: [
        Expanded(
          child: OutlinedButton(
            onPressed: isRunning ? onPause : onResume,
            child: Text(switch (controller.status) {
              TranslationStatus.running => '일시정지',
              TranslationStatus.failed => '다시 시도',
              _ => '번역 재개',
            }),
          ),
        ),
        Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              side: const BorderSide(color: AppColors.danger),
            ),
            onPressed: onStop,
            child: const Text('번역 끄기'),
          ),
        ),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final TranslationStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, color, background) = switch (status) {
      TranslationStatus.running => (
        '번역 중',
        AppColors.success,
        AppColors.successSoft,
      ),
      TranslationStatus.failed => (
        '번역 중단',
        AppColors.warning,
        AppColors.warningSoft,
      ),
      _ => ('일시정지', AppColors.textSecondary, AppColors.backgroundSubtle),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

class _Statistic extends StatelessWidget {
  const _Statistic({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: textTheme.titleSmall?.copyWith(fontSize: 16)),
          Text(label, style: textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _RecentItem extends StatelessWidget {
  const _RecentItem({required this.item});

  final TranslatedItem item;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.backgroundSubtle,
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Row(
        spacing: AppSpacing.small,
        children: [
          Expanded(
            child: Text(
              item.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall,
            ),
          ),
          Flexible(
            child: Text(
              item.translatedText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleSmall?.copyWith(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
