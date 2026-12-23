import 'dart:math' as math;

import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/translator/accessibility_preview.dart';
import 'package:albino_client/features/translator/broadcast_preview.dart';
import 'package:albino_client/features/translator/desktop_icons.dart';
import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:albino_client/features/translator/home_landing.dart';
import 'package:albino_client/features/translator/translation_preview.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

enum DesktopSection { home, personal, broadcast, accessibility }

/// Desktop presentation of the home and the three mode views.
class DesktopWorkspace extends StatelessWidget {
  const DesktopWorkspace({
    required this.section,
    required this.onSectionChanged,
    required this.session,
    required this.source,
    required this.target,
    required this.region,
    required this.onSettings,
    required this.onSelectRegion,
    required this.onStart,
    required this.onFlowPreview,
    required this.showDevelopmentPreview,
    this.onShowControls,
    this.controlsError,
    this.errorNotice,
    super.key,
  });

  final DesktopSection section;
  final ValueChanged<DesktopSection> onSectionChanged;
  final TranslationSession session;
  final String source;
  final String target;
  final Rect? region;
  final VoidCallback onSettings;
  final VoidCallback onSelectRegion;
  final VoidCallback onStart;
  final VoidCallback onFlowPreview;
  final bool showDevelopmentPreview;
  final VoidCallback? onShowControls;
  final String? controlsError;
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
                        onAccessibility: () =>
                            onSectionChanged(DesktopSection.accessibility),
                      ),
                      DesktopSection.personal => _personal(viewport.maxHeight),
                      DesktopSection.broadcast => const BroadcastPreview(),
                      DesktopSection.accessibility =>
                        const AccessibilityPreview(),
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
            _SecondaryButton(label: '작은 제어 창', onPressed: onShowControls),
          if (showDevelopmentPreview)
            TextButton(
              onPressed: onFlowPreview,
              child: const Text('개발 진단 · UI 흐름'),
            ),
          _SecondaryButton(label: '선택 영역 번역', onPressed: onSelectRegion),
        ],
      ),
      const SizedBox(height: 16),
      _toolbar(),
      if (errorNotice != null) ...[const SizedBox(height: 12), errorNotice!],
      if (controlsError != null) ...[
        const SizedBox(height: 12),
        Text('작은 제어 창을 열지 못했어요. 다시 시도하세요. ($controlsError)'),
      ],
      const SizedBox(height: 16),
      LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 820) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _previewCard(constraints.maxWidth, viewportHeight),
                const SizedBox(height: 18),
                _SentencesCard(active: active),
              ],
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _previewCard(
                    constraints.maxWidth - 318,
                    viewportHeight,
                  ),
                ),
                const SizedBox(width: 18),
                SizedBox(width: 300, child: _SentencesCard(active: active)),
              ],
            ),
          );
        },
      ),
    ],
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
              TranslationState.running => const DesktopBadge(
                '번역 중 · 테스트',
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
            const _ToolbarField(label: '캡처 대상', value: '연결 전'),
            _ToolbarField(label: '언어', value: '$source → $target'),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (active) ...[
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
              _SecondaryButton(
                label: session.state == TranslationState.paused ? '재개' : '일시정지',
                onPressed: session.busy
                    ? null
                    : session.state == TranslationState.paused
                    ? session.resume
                    : session.pause,
              ),
              const SizedBox(width: 10),
              _SecondaryButton(
                label: '종료',
                borderColor: DesktopColors.danger,
                onPressed: session.busy ? null : session.stop,
              ),
            ] else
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
        ),
      ],
    ),
  );

  /// Page padding, header, toolbar, gaps and the preview title around the scene.
  static const _previewChrome = 243.0;

  Widget _previewCard(double cardWidth, double viewportHeight) => DesktopCard(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(
          height: 52,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '화면 미리보기',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                ),
                DesktopBadge('예시 화면 · 실제 캡처 연결 전'),
              ],
            ),
          ),
        ),
        TranslationPreview(
          size: Size(
            cardWidth - 2,
            math.min(
              (cardWidth - 2) * 460 / 686,
              math.max(390, viewportHeight - _previewChrome),
            ),
          ),
          showOriginal: !active || session.original,
          region: region,
        ),
      ],
    ),
  );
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
                    _item(
                      DesktopSection.accessibility,
                      '접근성',
                      DesktopIconShape.accessibility,
                      DesktopColors.accessibilityDark,
                      DesktopColors.accessibilitySoft,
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
        selected: selected,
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
      Text(
        value,
        style: const TextStyle(
          fontSize: 14,
          height: 20 / 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({
    required this.label,
    required this.onPressed,
    this.borderColor = DesktopColors.borderStrong,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color borderColor;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    style: OutlinedButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: DesktopColors.text,
      minimumSize: const Size(0, 40),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      side: BorderSide(color: borderColor),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    onPressed: onPressed,
    child: Text(label),
  );
}

class _SentencesCard extends StatelessWidget {
  const _SentencesCard({required this.active});

  final bool active;

  static const _examples = [
    ('간판 · 화면 중앙 왼쪽', 'ITEM SHOP', '아이템 상점'),
    ('퀘스트 · 화면 오른쪽 상단', 'Find the village', '마을 찾기'),
    ('NPC 대화 · 화면 오른쪽 하단', 'Welcome, adventurer!', '환영합니다, 모험가님!'),
  ];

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
                if (active)
                  Text(
                    '예시 ${_examples.length}개',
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
            if (!active)
              const Text(
                '번역 시작 후 예시 문장이 표시됩니다.',
                style: TextStyle(
                  fontSize: 12,
                  color: DesktopColors.textSecondary,
                ),
              )
            else
              for (final (kind, original, translated) in _examples)
                _sentence(kind, original, translated),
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
                  '문맥 기반 AI 번역 · 연결 전',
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

  Widget _sentence(String kind, String original, String translated) =>
      Container(
        margin: const EdgeInsets.only(bottom: 13),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: DesktopColors.background,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    kind,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 17 / 12,
                      fontWeight: FontWeight.w500,
                      color: DesktopColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const DesktopBadge('예시'),
              ],
            ),
            const SizedBox(height: 7),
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
