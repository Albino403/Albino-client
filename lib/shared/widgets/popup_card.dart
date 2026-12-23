import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_gradients.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/core/theme/app_spacing.dart';
import 'package:albino_client/shared/widgets/albino_logo.dart';
import 'package:flutter/material.dart';

/// 로고 머리글, 본문, 아래쪽 버튼으로 이루어진 피그마의 팝업 카드.
class PopupCard extends StatelessWidget {
  const PopupCard({required this.body, required this.footer, super.key});

  final List<Widget> body;
  final List<Widget> footer;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      width: 360,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.backgroundSurface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2E0D1226),
            offset: Offset(0, 10),
            blurRadius: 28,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.large,
              vertical: AppSpacing.medium,
            ),
            decoration: const BoxDecoration(gradient: AppGradients.preview),
            child: Row(
              children: [
                const AlbinoLogo(),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '알비노',
                      style: textTheme.titleSmall?.copyWith(
                        color: AppColors.textInverse,
                      ),
                    ),
                    Text(
                      '실시간 화면 번역',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textInverseMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.large),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.medium,
                children: body,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.large,
              vertical: 12,
            ),
            decoration: const BoxDecoration(color: AppColors.backgroundApp),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              spacing: AppSpacing.small,
              children: footer,
            ),
          ),
        ],
      ),
    );
  }
}
