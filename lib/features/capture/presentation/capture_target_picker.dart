import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/core/theme/app_spacing.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:flutter/material.dart';

class CaptureTargetPicker extends StatelessWidget {
  const CaptureTargetPicker({
    required this.targets,
    required this.isLoading,
    required this.onSelected,
    required this.onRefresh,
    super.key,
  });

  final List<CaptureTarget> targets;
  final bool isLoading;
  final ValueChanged<CaptureTarget> onSelected;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final windows = targets.where(
      (target) => target.kind == CaptureTargetKind.window,
    );
    final monitors = targets.where(
      (target) => target.kind == CaptureTargetKind.monitor,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('번역할 화면을 선택하세요', style: textTheme.titleMedium),
            ),
            TextButton(
              onPressed: isLoading ? null : onRefresh,
              child: const Text('새로고침'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.medium),
        Expanded(
          child: targets.isEmpty
              ? Center(
                  child: Text(
                    isLoading ? '화면을 찾고 있어요.' : '선택할 수 있는 화면이 없어요.',
                    style: textTheme.bodyMedium,
                  ),
                )
              : ListView(
                  children: [
                    if (windows.isNotEmpty) ...[
                      Text('프로그램 창', style: textTheme.labelSmall),
                      for (final target in windows)
                        _TargetTile(
                          label: target.title,
                          target: target,
                          onSelected: onSelected,
                        ),
                      const SizedBox(height: AppSpacing.large),
                    ],
                    if (monitors.isNotEmpty) ...[
                      Text('화면 전체', style: textTheme.labelSmall),
                      for (final (index, target) in monitors.indexed)
                        _TargetTile(
                          label:
                              '모니터 ${index + 1}'
                              '${target.isPrimary ? ' (주 모니터)' : ''}',
                          target: target,
                          onSelected: onSelected,
                        ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _TargetTile extends StatelessWidget {
  const _TargetTile({
    required this.label,
    required this.target,
    required this.onSelected,
  });

  final String label;
  final CaptureTarget target;
  final ValueChanged<CaptureTarget> onSelected;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final size = target.bounds;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Material(
        color: AppColors.backgroundSurface,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: AppColors.borderDefault),
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onSelected(target),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(
                  target.kind == CaptureTargetKind.window
                      ? Icons.web_asset
                      : Icons.desktop_windows_outlined,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelMedium,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${size.width} × ${size.height}',
                  style: textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
