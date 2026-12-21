import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/features/history/presentation/history_controller.dart';
import 'package:flutter/material.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({required this.history, super.key});

  final HistoryController history;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ListenableBuilder(
              listenable: history,
              builder: (context, _) {
                final entries = history.entries;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('처음으로'),
                        ),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.danger,
                          ),
                          onPressed: entries.isEmpty ? null : history.clear,
                          child: const Text('모두 삭제'),
                        ),
                      ],
                    ),
                    Text('번역 기록', style: textTheme.titleMedium),
                    if (history.hasStorageError)
                      Text(
                        '기록 파일을 바꾸지 못했어요. 앱을 다시 켜면 이전 기록이 보일 수 있어요.',
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.danger,
                        ),
                      ),
                    Expanded(
                      child: entries.isEmpty
                          ? Center(
                              child: Text(
                                '저장한 번역이 없어요.',
                                style: textTheme.bodyMedium,
                              ),
                            )
                          : ListView.separated(
                              itemCount: entries.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 6),
                              itemBuilder: (context, index) {
                                final entry = entries[index];
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.backgroundSurface,
                                    border: Border.all(
                                      color: AppColors.borderDefault,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.medium,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        entry.text,
                                        style: textTheme.bodySmall,
                                      ),
                                      Text(
                                        entry.translatedText,
                                        style: textTheme.labelMedium,
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
