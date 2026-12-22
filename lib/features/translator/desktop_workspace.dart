import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/translator/desktop_style.dart';
import 'package:albino_client/features/translator/translation_preview.dart';
import 'package:flutter/material.dart';

/// Desktop presentation of the home and personal translation views.
class DesktopWorkspace extends StatelessWidget {
  const DesktopWorkspace({
    required this.personal,
    required this.session,
    required this.region,
    required this.showHome,
    required this.showPersonal,
    required this.onSettings,
    required this.onSelectRegion,
    required this.onStart,
    this.onShowControls,
    this.controlsError,
    this.errorNotice,
    super.key,
  });

  final bool personal;
  final TranslationSession session;
  final Rect? region;
  final VoidCallback showHome;
  final VoidCallback showPersonal;
  final VoidCallback onSettings;
  final VoidCallback onSelectRegion;
  final VoidCallback onStart;
  final VoidCallback? onShowControls;
  final String? controlsError;
  final Widget? errorNotice;

  bool get active =>
      session.state == TranslationState.running ||
      session.state == TranslationState.paused;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: DesktopStyle.background,
    body: SafeArea(
      child: Row(
        children: [
          SizedBox(
            width: 184,
            child: ColoredBox(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 8),
                    const Text(
                      'ALBINO',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.5,
                        color: DesktopStyle.ink,
                      ),
                    ),
                    const Text(
                      'FOR WINDOWS',
                      style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 1.2,
                        color: DesktopStyle.muted,
                      ),
                    ),
                    const SizedBox(height: 32),
                    _NavigationItem(
                      icon: Icons.home_outlined,
                      label: '홈',
                      selected: !personal,
                      onTap: showHome,
                    ),
                    _NavigationItem(
                      icon: Icons.translate,
                      label: '개인 번역',
                      selected: personal,
                      onTap: showPersonal,
                    ),
                    const Spacer(),
                    _NavigationItem(
                      icon: Icons.settings_outlined,
                      label: '설정',
                      selected: false,
                      onTap: onSettings,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '데스크톱 앱 · MVP',
                      style: TextStyle(fontSize: 11, color: DesktopStyle.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const VerticalDivider(width: 1, color: DesktopStyle.border),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: personal ? _personal() : _home(),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _home() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Panel(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Column(
            children: const [
              _Badge(label: '실시간 번역 · WINDOWS', centered: true),
              SizedBox(height: 12),
              Text(
                'ALBINO',
                style: TextStyle(
                  fontSize: 44,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2,
                  color: DesktopStyle.ink,
                ),
              ),
              Text(
                '언어와 장애의 장벽을 넘어',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: DesktopStyle.ink,
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 24),
      const Text(
        '사용 목적에 맞는 모드를 선택하세요.',
        style: TextStyle(color: DesktopStyle.muted),
      ),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: 300,
          child: _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: CircleAvatar(
                    backgroundColor: DesktopStyle.selected,
                    child: Icon(Icons.translate, color: DesktopStyle.accent),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  '개인 번역',
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                const Text(
                  '화면 글자와 영상 자막을 한국어 오버레이로 표시합니다.',
                  style: TextStyle(height: 1.5, color: DesktopStyle.muted),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: DesktopStyle.accent,
                  ),
                  onPressed: showPersonal,
                  child: const Text('시작하기'),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  Widget _personal() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          const Expanded(
            child: Text(
              '개인 번역 모드',
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w800,
                color: DesktopStyle.ink,
              ),
            ),
          ),
          if (onShowControls != null) ...[
            OutlinedButton(
              onPressed: onShowControls,
              child: const Text('작은 제어 창'),
            ),
            const SizedBox(width: 8),
          ],
          OutlinedButton.icon(
            onPressed: onSelectRegion,
            icon: const Icon(Icons.crop, size: 18),
            label: const Text('선택 영역 번역'),
          ),
        ],
      ),
      const SizedBox(height: 12),
      _Panel(
        child: Row(
          children: [
            Expanded(
              child: _Badge(
                label: switch (session.state) {
                  TranslationState.running => '번역 중 · 테스트',
                  TranslationState.paused => '일시정지',
                  TranslationState.error => '연결 오류',
                  _ => '대기 중',
                },
              ),
            ),
            if (active) ...[
              const Text('원본 보기'),
              Switch(
                value: session.original,
                onChanged: session.busy
                    ? null
                    : (_) => session.toggleOriginal(),
              ),
              OutlinedButton(
                onPressed: session.busy
                    ? null
                    : session.state == TranslationState.paused
                    ? session.resume
                    : session.pause,
                child: Text(
                  session.state == TranslationState.paused ? '재개' : '일시정지',
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: session.busy ? null : session.stop,
                child: const Text('종료'),
              ),
            ] else
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: DesktopStyle.accent,
                ),
                onPressed: session.busy ? null : onStart,
                child: const Text('번역 시작'),
              ),
          ],
        ),
      ),
      if (errorNotice != null) ...[const SizedBox(height: 12), errorNotice!],
      if (controlsError != null) ...[
        const SizedBox(height: 12),
        Text('작은 제어 창을 열지 못했어요. 다시 시도하세요. ($controlsError)'),
      ],
      const SizedBox(height: 16),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: _Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '화면 미리보기',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  TranslationPreview(
                    showOriginal: !active || session.original,
                    showScreenText: true,
                    showCaptions: true,
                    region: region,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '예시 화면 · 실제 캡처 연결 전',
                    style: TextStyle(fontSize: 12, color: DesktopStyle.muted),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 1,
            child: _Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '인식한 문장',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  if (!active)
                    const Text(
                      '번역 시작 후 예시 문장이 표시됩니다.',
                      style: TextStyle(fontSize: 12, color: DesktopStyle.muted),
                    )
                  else
                    for (final pair in const [
                      ('ITEM SHOP', '아이템 상점'),
                      ('Find the village', '마을 찾기'),
                      ('Welcome, adventurer!', '환영합니다, 모험가님!'),
                    ])
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: DesktopStyle.background,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pair.$1,
                              style: const TextStyle(
                                fontSize: 11,
                                color: DesktopStyle.muted,
                              ),
                            ),
                            Text(
                              pair.$2,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ),
        ],
      ),
    ],
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: DesktopStyle.surface,
      border: Border.all(color: DesktopStyle.border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, this.centered = false});

  final String label;
  final bool centered;

  @override
  Widget build(BuildContext context) => Align(
    alignment: centered ? Alignment.center : Alignment.centerLeft,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: DesktopStyle.selected,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: DesktopStyle.accent,
          ),
        ),
      ),
    ),
  );
}

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Material(
      color: selected ? DesktopStyle.selected : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          child: Row(
            children: [
              Icon(
                icon,
                size: 19,
                color: selected ? DesktopStyle.accent : DesktopStyle.muted,
              ),
              const SizedBox(width: 10),
              Text(
                label,
                style: TextStyle(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? DesktopStyle.accent : DesktopStyle.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
