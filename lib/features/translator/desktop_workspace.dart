import 'dart:math' as math;

import 'package:albino_client/features/broadcast/broadcast_controller.dart';
import 'package:albino_client/features/broadcast/broadcast_screen.dart';
import 'package:albino_client/features/captions/presentation/caption_controller.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/capture/domain/captured_frame.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/settings/domain/translation_mode.dart';
import 'package:albino_client/features/translation/domain/translation_result.dart';
import 'package:albino_client/features/translator/caption_card.dart';
import 'package:albino_client/features/translator/capture_preview.dart';
import 'package:albino_client/features/translator/desktop_icons.dart';
import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:albino_client/features/translator/home_landing.dart';
import 'package:albino_client/features/translator/speech_section.dart';
import 'package:albino_client/features/translator/translation_preview.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

enum DesktopSection { home, personal, broadcast }

/// Desktop presentation of the home and the two mode views.
class DesktopWorkspace extends StatelessWidget {
  const DesktopWorkspace({
    required this.section,
    required this.onSectionChanged,
    required this.session,
    required this.mode,
    required this.onModeChanged,
    required this.captions,
    required this.broadcast,
    required this.loadTargets,
    required this.source,
    required this.target,
    required this.captureTarget,
    required this.frame,
    required this.result,
    this.waiting = false,
    required this.onSettings,
    required this.onSelectRegion,
    required this.onChooseTarget,
    required this.onStart,
    required this.onFlowPreview,
    required this.showDevelopmentPreview,
    this.onShowControls,
    this.controlsError,
    this.shortcutsFailed = false,
    this.errorNotice,
    super.key,
  });

  final DesktopSection section;
  final ValueChanged<DesktopSection> onSectionChanged;
  final TranslationSession session;

  /// What is translated. It can only be changed between sessions.
  final TranslationMode mode;
  final ValueChanged<TranslationMode> onModeChanged;
  final CaptionController captions;
  final BroadcastController broadcast;

  /// Lists the windows and monitors that can be broadcast.
  final Future<List<CaptureTarget>> Function() loadTargets;
  final String source;
  final String target;

  /// The chosen window, or null before the user picks one.
  final String? captureTarget;

  /// The latest translated frame and its result, or null before the first one.
  final CapturedFrame? frame;
  final TranslationResult? result;

  /// Whether translation runs but its result cannot be seen now.
  final bool waiting;
  final VoidCallback onSettings;
  final VoidCallback onSelectRegion;
  final VoidCallback onChooseTarget;
  final VoidCallback onStart;
  final VoidCallback onFlowPreview;
  final bool showDevelopmentPreview;
  final VoidCallback? onShowControls;
  final String? controlsError;

  /// Whether the global shortcuts could not be registered.
  final bool shortcutsFailed;
  final Widget? errorNotice;

  bool get active =>
      session.state == TranslationState.running ||
      session.state == TranslationState.paused;

  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(textTheme: figmaTextTheme(context)),
    child: Scaffold(
      backgroundColor: DesktopColors.background,
      body: DefaultTextStyle.merge(
        style: const TextStyle(
          fontFamily: 'Noto Sans KR',
          letterSpacing: 0,
          height: 1.448,
          color: DesktopColors.text,
        ),
        child: SafeArea(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Sidebar(
                section: section,
                onSectionChanged: onSectionChanged,
                onSettings: onSettings,
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, viewport) => SingleChildScrollView(
                    key: ValueKey(section),
                    padding: EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: section == DesktopSection.home ? 26 : 20,
                    ),
                    child: switch (section) {
                      DesktopSection.home => HomeLanding(
                        onPersonal: () =>
                            onSectionChanged(DesktopSection.personal),
                        onBroadcast: () =>
                            onSectionChanged(DesktopSection.broadcast),
                      ),
                      DesktopSection.personal => _personal(viewport.maxHeight),
                      DesktopSection.broadcast => BroadcastScreen(
                        controller: broadcast,
                        loadTargets: loadTargets,
                        showStateExamples: showDevelopmentPreview,
                      ),
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _personal(double viewportHeight) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      DesktopPageHeader(
        title: '개인 번역 모드',
        subtitle: '게임, 영상, 프로그램 화면의 글자를 한국어로 번역합니다.',
        actions: [
          if (onShowControls != null)
            DesktopSecondaryButton(label: '작은 제어 창', onPressed: onShowControls),
          if (showDevelopmentPreview)
            TextButton(
              onPressed: onFlowPreview,
              child: const Text('개발 진단 · UI 흐름'),
            ),
          DesktopSecondaryButton(
            label: '선택 영역 번역',
            onPressed: session.busy || !mode.usesScreen ? null : onSelectRegion,
          ),
        ],
      ),
      const SizedBox(height: 16),
      _toolbar(),
      // Only sentences from the screen are read aloud.
      if (mode.usesScreen) ...[
        const SizedBox(height: 12),
        const SpeechSection(),
      ],
      if (errorNotice != null) ...[const SizedBox(height: 12), errorNotice!],
      if (controlsError != null) ...[
        const SizedBox(height: 12),
        Text('작은 제어 창을 열지 못했어요. 다시 시도하세요. ($controlsError)'),
      ],
      if (shortcutsFailed) ...[
        const SizedBox(height: 12),
        const Text(
          '단축키를 켜지 못했어요. 다른 프로그램이 같은 단축키를 쓰고 있을 수 있어요. 번역은 버튼으로 조작할 수 있어요.',
        ),
      ],
      if (mode.usesAudio) ...[
        const SizedBox(height: 16),
        CaptionCard(captions: captions, state: session.state),
      ],
      if (mode.usesScreen) ...[
        const SizedBox(height: 16),
        _screenResults(viewportHeight),
      ],
    ],
  );

  Widget _screenResults(double viewportHeight) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 820) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _previewCard(constraints.maxWidth, viewportHeight),
            const SizedBox(height: 18),
            _SentencesCard(active: active, result: result),
          ],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _previewCard(constraints.maxWidth - 318, viewportHeight),
            ),
            const SizedBox(width: 18),
            SizedBox(
              width: 300,
              child: _SentencesCard(active: active, result: result),
            ),
          ],
        ),
      );
    },
  );

  Widget _toolbar() => DesktopCard(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 20,
      runSpacing: 12,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 20,
          runSpacing: 8,
          children: [
            switch (session.state) {
              TranslationState.running
                  when !mode.usesScreen &&
                      captions.status == CaptionStatus.failed =>
                const DesktopBadge(
                  '자막 오류',
                  background: DesktopColors.broadcastSoft,
                  dot: DesktopColors.danger,
                  foreground: DesktopColors.broadcastDark,
                ),
              TranslationState.running when waiting => const DesktopBadge(
                '표시 대기',
              ),
              TranslationState.running
                  when mode.usesScreen && !session.overlayVisible =>
                const DesktopBadge('번역 숨김'),
              TranslationState.running => const DesktopBadge(
                '번역 중',
                background: DesktopColors.accessibilitySoft,
                dot: DesktopColors.accessibility,
                foreground: DesktopColors.text,
              ),
              TranslationState.paused => const DesktopBadge('일시정지'),
              TranslationState.error => const DesktopBadge(
                '연결 오류',
                background: DesktopColors.broadcastSoft,
                dot: DesktopColors.danger,
                foreground: DesktopColors.broadcastDark,
              ),
              _ => const DesktopBadge('대기 중'),
            },
            if (active)
              _ToolbarField(label: '번역 대상', value: mode.label)
            else
              _ModePicker(
                mode: mode,
                onChanged: session.busy ? null : onModeChanged,
              ),
            _ToolbarField(label: '캡처 대상', value: captureTarget ?? '선택 전'),
            _ToolbarField(label: '언어', value: '$source → $target'),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (active) ...[
              if (mode.usesScreen) ...[
                const Text(
                  '원본 보기',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                ),
                const SizedBox(width: 8),
                WindowsToggle(
                  label: '원본 보기',
                  value: session.original,
                  color: DesktopColors.personal,
                  onChanged: session.busy
                      ? null
                      : (_) => session.toggleOriginal(),
                ),
                const SizedBox(width: 10),
              ],
              DesktopSecondaryButton(
                label: session.state == TranslationState.paused ? '재개' : '일시정지',
                onPressed: session.busy
                    ? null
                    : session.state == TranslationState.paused
                    ? session.resume
                    : session.pause,
              ),
              const SizedBox(width: 10),
              DesktopSecondaryButton(
                label: '종료',
                borderColor: DesktopColors.danger,
                onPressed: session.busy ? null : session.stop,
              ),
            ] else ...[
              if (mode.usesScreen) ...[
                DesktopSecondaryButton(
                  label: captureTarget == null ? '대상 창 선택' : '대상 변경',
                  onPressed: session.busy ? null : onChooseTarget,
                ),
                const SizedBox(width: 10),
              ],
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: DesktopColors.personal,
                  minimumSize: const Size(0, 40),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: session.busy ? null : onStart,
                child: const Text('번역 시작'),
              ),
            ],
          ],
        ),
      ],
    ),
  );

  /// Page padding, header, toolbar, speech row, gaps and the preview title around the scene.
  static const _previewChrome = 321.0;

  Widget _previewCard(double cardWidth, double viewportHeight) {
    final size = Size(
      cardWidth - 2,
      math.min(
        (cardWidth - 2) * 460 / 686,
        math.max(390, viewportHeight - _previewChrome),
      ),
    );
    return DesktopCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 52,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      '화면 미리보기',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (!active) const DesktopBadge('예시 화면'),
                ],
              ),
            ),
          ),
          if (active)
            CapturePreview(
              size: size,
              frame: frame,
              result: result,
              showOriginal: session.original,
            )
          else
            TranslationPreview(size: size, showOriginal: true),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.section,
    required this.onSectionChanged,
    required this.onSettings,
  });

  final DesktopSection section;
  final ValueChanged<DesktopSection> onSectionChanged;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) => Container(
    width: 220,
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(right: BorderSide(color: DesktopColors.border)),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 22, 15, 22),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        children: [
                          Image.asset(
                            'assets/images/albino_logo.png',
                            width: 36,
                            height: 36,
                            excludeFromSemantics: true,
                          ),
                          const SizedBox(width: 10),
                          const Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'ALBINO',
                                style: TextStyle(
                                  fontSize: 22,
                                  height: 31 / 22,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                    const Text(
                      '워크스페이스',
                      style: TextStyle(
                        fontSize: 12,
                        height: 17 / 12,
                        fontWeight: FontWeight.w700,
                        color: DesktopColors.textSecondary,
                      ),
                    ),
                    _item(
                      DesktopSection.home,
                      '홈',
                      DesktopIconShape.home,
                      DesktopColors.text,
                      DesktopColors.subtle,
                    ),
                    _item(
                      DesktopSection.personal,
                      '개인 번역',
                      DesktopIconShape.translate,
                      DesktopColors.personalDark,
                      DesktopColors.personalSoft,
                    ),
                    _item(
                      DesktopSection.broadcast,
                      '방송',
                      DesktopIconShape.broadcast,
                      DesktopColors.broadcastDark,
                      DesktopColors.broadcastSoft,
                    ),
                    _NavigationItem(
                      icon: DesktopIconShape.settings,
                      label: '설정',
                      onTap: onSettings,
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 24, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ALBINO FOR WINDOWS',
                        style: TextStyle(
                          fontSize: 12,
                          height: 17 / 12,
                          fontWeight: FontWeight.w700,
                          color: DesktopColors.textSecondary,
                        ),
                      ),
                      SizedBox(height: 5),
                      Text(
                        '데스크톱 앱 · MVP',
                        style: TextStyle(
                          fontSize: 12,
                          height: 17 / 12,
                          color: DesktopColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _item(
    DesktopSection value,
    String label,
    DesktopIconShape icon,
    Color color,
    Color background,
  ) => _NavigationItem(
    key: ValueKey('nav-${value.name}'),
    icon: icon,
    label: label,
    selected: section == value,
    selectedColor: color,
    selectedBackground: background,
    onTap: () => onSectionChanged(value),
  );
}

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.selectedColor = DesktopColors.text,
    this.selectedBackground = DesktopColors.subtle,
    super.key,
  });

  final DesktopIconShape icon;
  final String label;
  final bool selected;
  final Color selectedColor;
  final Color selectedBackground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? selectedColor : DesktopColors.textSecondary;
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Semantics(
        button: true,
        // Windows reports an explicit false as selected.
        selected: selected ? true : null,
        child: Material(
          color: selected ? selectedBackground : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: onTap,
            child: SizedBox(
              height: 44,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    DesktopIcon(icon, color: color),
                    const SizedBox(width: 12),
                    Text(
                      label,
                      style: TextStyle(
                        fontFamily: 'Noto Sans KR',
                        fontSize: 14,
                        height: 20 / 14,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModePicker extends StatelessWidget {
  const _ModePicker({required this.mode, required this.onChanged});

  final TranslationMode mode;
  final ValueChanged<TranslationMode>? onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: '번역 대상',
    child: SegmentedButton<TranslationMode>(
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        selectedBackgroundColor: DesktopColors.personalSoft,
        selectedForegroundColor: DesktopColors.personalDark,
        side: const BorderSide(color: DesktopColors.borderStrong),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontFamily: 'Noto Sans KR', fontSize: 13),
      ),
      segments: [
        for (final value in TranslationMode.values)
          ButtonSegment(value: value, label: Text(value.label)),
      ],
      selected: {mode},
      onSelectionChanged: onChanged == null
          ? null
          : (selected) => onChanged!(selected.single),
    ),
  );
}

class _ToolbarField extends StatelessWidget {
  const _ToolbarField({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          height: 17 / 12,
          color: DesktopColors.textSecondary,
        ),
      ),
      const SizedBox(height: 2),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );
}

class _SentencesCard extends StatelessWidget {
  const _SentencesCard({required this.active, required this.result});

  final bool active;
  final TranslationResult? result;

  /// Keeps a screen full of text from stretching the page.
  static const _maxShown = 20;

  String? get _message {
    if (!active) return '번역을 시작하면 인식한 문장이 표시됩니다.';
    final result = this.result;
    if (result == null) return '번역 결과를 기다리고 있어요.';
    if (result.items.isEmpty) return '화면에서 번역한 글자가 없어요.';
    return null;
  }

  @override
  Widget build(BuildContext context) => DesktopCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '인식된 문장',
                    style: TextStyle(
                      fontSize: 16,
                      height: 23 / 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (active && result != null)
                  Text(
                    '${result!.items.length}개',
                    style: const TextStyle(
                      fontSize: 12,
                      height: 17 / 12,
                      fontWeight: FontWeight.w500,
                      color: DesktopColors.textSecondary,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 13),
            if (_message case final message?)
              Text(
                message,
                style: const TextStyle(
                  fontSize: 12,
                  color: DesktopColors.textSecondary,
                ),
              )
            else ...[
              for (final item in result!.items.take(_maxShown))
                _sentence(item.text, item.translatedText),
              if (result!.items.length > _maxShown)
                Text(
                  '외 ${result!.items.length - _maxShown}개',
                  style: const TextStyle(
                    fontSize: 12,
                    color: DesktopColors.textSecondary,
                  ),
                ),
            ],
          ],
        ),
        Container(
          margin: const EdgeInsets.only(top: 13),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: DesktopColors.subtle,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Row(
            children: [
              SizedBox.square(
                dimension: 7,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: DesktopColors.textSecondary,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  '문맥 기반 AI 번역',
                  style: TextStyle(
                    fontSize: 12,
                    height: 17 / 12,
                    fontWeight: FontWeight.w700,
                    color: DesktopColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _sentence(String original, String translated) => Container(
    margin: const EdgeInsets.only(bottom: 13),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: DesktopColors.background,
      borderRadius: BorderRadius.circular(9),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '원문  $original',
          style: const TextStyle(
            fontSize: 12,
            height: 17 / 12,
            color: DesktopColors.textSecondary,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          translated,
          style: const TextStyle(
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}
