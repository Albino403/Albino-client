import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/features/settings/domain/app_settings.dart';
import 'package:albino_client/features/settings/domain/translation_mode.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:albino_client/shared/widgets/popup_card.dart';
import 'package:flutter/material.dart';

/// 서비스 소개와 번역 시작. (PAGE-01)
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    required this.settings,
    required this.onSettingsChanged,
    required this.onOpenHistory,
    required this.onStart,
    this.onOpenOverlayPoc,
    super.key,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onSettingsChanged;
  final VoidCallback onOpenHistory;
  final VoidCallback onStart;

  /// 파트 B 오버레이 검증 화면. 개발 환경에서만 전달한다.
  final VoidCallback? onOpenOverlayPoc;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final fieldStyle = textTheme.bodyMedium?.copyWith(
      color: AppColors.textPrimary,
    );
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
              _LanguageField(
                label: '원본 언어',
                child: DropdownButton<SourceLanguage>(
                  value: settings.source,
                  isExpanded: true,
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  style: fieldStyle,
                  onChanged: (value) {
                    if (value != null) {
                      onSettingsChanged(settings.copyWith(source: value));
                    }
                  },
                  items: const [
                    DropdownMenuItem(
                      value: SourceLanguage.automatic,
                      child: Text('자동 감지'),
                    ),
                    DropdownMenuItem(
                      value: SourceLanguage.english,
                      child: Text('영어'),
                    ),
                  ],
                ),
              ),
              _LanguageField(
                label: '대상 언어',
                child: Text('한국어', style: fieldStyle),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  Text('번역 대상', style: textTheme.labelSmall),
                  SegmentedButton<TranslationMode>(
                    showSelectedIcon: false,
                    segments: [
                      for (final mode in TranslationMode.values)
                        ButtonSegment(value: mode, label: Text(mode.label)),
                    ],
                    selected: {settings.mode},
                    onSelectionChanged: (selected) => onSettingsChanged(
                      settings.copyWith(mode: selected.single),
                    ),
                  ),
                  if (settings.mode.usesAudio)
                    Text('영상 자막은 영어 음성만 번역해요.', style: textTheme.bodySmall),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('번역 기록 저장', style: textTheme.labelMedium),
                        Text(
                          '번역한 문장을 이 PC에만 저장해요.',
                          style: textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: settings.saveHistory,
                    onChanged: (value) => onSettingsChanged(
                      settings.copyWith(saveHistory: value),
                    ),
                  ),
                ],
              ),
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
                  '선택한 화면과 소리만 서버에서 잠깐 분석하고 저장하지 않아요.',
                  style: textTheme.bodySmall,
                ),
              ),
            ],
            footer: [
              TextButton(onPressed: onOpenHistory, child: const Text('기록')),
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
  const _LanguageField({required this.label, required this.child});

  final String label;
  final Widget child;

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
          child: child,
        ),
      ],
    );
  }
}
