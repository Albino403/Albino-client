import 'package:albino_client/features/translator/desktop_icons.dart';
import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:flutter/material.dart';

/// Windows desktop home based on the Figma mode selection screen.
class HomeLanding extends StatelessWidget {
  const HomeLanding({
    required this.onPersonal,
    required this.onBroadcast,
    required this.onAccessibility,
    super.key,
  });

  final VoidCallback onPersonal;
  final VoidCallback onBroadcast;
  final VoidCallback onAccessibility;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _Banner(),
      const SizedBox(height: 21),
      const Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          Text(
            '모드 선택',
            style: TextStyle(
              fontSize: 22,
              height: 31 / 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            '사용 목적에 맞는 모드를 선택하세요.',
            style: TextStyle(fontSize: 14, color: DesktopColors.textSecondary),
          ),
        ],
      ),
      const SizedBox(height: 14),
      LayoutBuilder(
        builder: (context, constraints) {
          const gap = 18.0;
          final columns = constraints.maxWidth >= 850
              ? 3
              : constraints.maxWidth >= 560
              ? 2
              : 1;
          final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              SizedBox(
                key: const ValueKey('home-personal-card'),
                width: width,
                child: _ModeCard(
                  title: '개인 번역',
                  description: '화면 속 글자를 한국어로 번역',
                  icon: DesktopIconShape.translate,
                  color: DesktopColors.personal,
                  iconColor: DesktopColors.personalDark,
                  softColor: DesktopColors.personalSoft,
                  buttonTextColor: Colors.white,
                  features: const [
                    '실시간 화면 번역 및 한국어 오버레이',
                    '선택 영역 번역',
                    '문맥 기반 AI 번역',
                  ],
                  onPressed: onPersonal,
                ),
              ),
              SizedBox(
                key: const ValueKey('home-broadcast-card'),
                width: width,
                child: _ModeCard(
                  title: '방송',
                  description: '알비노에서 바로 쓰는 방송 기능',
                  icon: DesktopIconShape.broadcast,
                  color: DesktopColors.broadcast,
                  iconColor: DesktopColors.broadcastDark,
                  softColor: DesktopColors.broadcastSoft,
                  buttonTextColor: DesktopColors.text,
                  features: const ['자체 방송 기능 준비 중', '세부 기능은 추후 확정'],
                  onPressed: onBroadcast,
                ),
              ),
              SizedBox(
                key: const ValueKey('home-accessibility-card'),
                width: width,
                child: _ModeCard(
                  title: '접근성',
                  description: '자막과 음성으로 화면을 더 쉽게 이용',
                  icon: DesktopIconShape.accessibility,
                  color: DesktopColors.accessibility,
                  iconColor: DesktopColors.accessibilityDark,
                  softColor: DesktopColors.accessibilitySoft,
                  buttonTextColor: DesktopColors.text,
                  features: const [
                    '청각장애인을 위한 음성 자막',
                    '시각장애인을 위한 번역문 TTS',
                    '화면낭독기 지원',
                    '자막 크기·고대비 설정',
                    '주요 효과음 인식 (추후 확장)',
                  ],
                  onPressed: onAccessibility,
                ),
              ),
            ],
          );
        },
      ),
      const SizedBox(height: 21),
      Container(
        constraints: const BoxConstraints(minHeight: 46),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: DesktopColors.border),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Row(
          children: [
            _Dot(size: 8, color: Color(0xff9ca3b4)),
            SizedBox(width: 9),
            Expanded(
              child: Text(
                '개발 중 · 번역, 방송, 접근성 기능은 아직 연결되지 않았어요',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: DesktopColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _Banner extends StatelessWidget {
  const _Banner();

  @override
  Widget build(BuildContext context) => Container(
    height: 200,
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: DesktopColors.border),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: DesktopColors.subtle,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Dot(size: 6, color: DesktopColors.personal),
              SizedBox(width: 7),
              Text(
                '실시간 AI 번역 · WINDOWS',
                style: TextStyle(
                  fontSize: 12,
                  height: 17 / 12,
                  fontWeight: FontWeight.w700,
                  color: DesktopColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'ALBINO',
          style: TextStyle(
            fontSize: 58,
            height: 72 / 58,
            letterSpacing: 2.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _Dot extends StatelessWidget {
  const _Dot({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.iconColor,
    required this.softColor,
    required this.buttonTextColor,
    required this.features,
    required this.onPressed,
  });

  final String title;
  final String description;
  final DesktopIconShape icon;
  final Color color;
  final Color iconColor;
  final Color softColor;
  final Color buttonTextColor;
  final List<String> features;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ReadingGroup(child: _card());

  Widget _card() => Container(
    height: 374,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: DesktopColors.border),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: softColor,
              borderRadius: BorderRadius.circular(13),
            ),
            child: DesktopIcon(
              icon,
              size: 26,
              strokeWidth: 1.9,
              color: iconColor,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          title,
          style: const TextStyle(
            fontSize: 22,
            height: 31 / 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          description,
          style: const TextStyle(
            fontSize: 12,
            height: 17 / 12,
            color: DesktopColors.textSecondary,
          ),
        ),
        const SizedBox(height: 14),
        for (final feature in features)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                _Dot(size: 5, color: color),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    feature,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, height: 20 / 14),
                  ),
                ),
              ],
            ),
          ),
        const Spacer(),
        _StartButton(
          semanticLabel: '$title 시작하기',
          color: color,
          textColor: buttonTextColor,
          onPressed: onPressed,
        ),
      ],
    ),
  );
}

/// Shows the Figma focus ring only while the button has keyboard focus.
class _StartButton extends StatefulWidget {
  const _StartButton({
    required this.semanticLabel,
    required this.color,
    required this.textColor,
    required this.onPressed,
  });

  final String semanticLabel;
  final Color color;
  final Color textColor;
  final VoidCallback onPressed;

  @override
  State<_StartButton> createState() => _StartButtonState();
}

class _StartButtonState extends State<_StartButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Container(
    height: 48,
    padding: const EdgeInsets.all(4),
    foregroundDecoration: BoxDecoration(
      border: Border.all(
        color: _focused ? widget.color : Colors.transparent,
        width: 2,
      ),
      borderRadius: BorderRadius.circular(10),
    ),
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: widget.color,
        foregroundColor: widget.textColor,
        minimumSize: const Size.fromHeight(40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(
          fontFamily: 'Noto Sans KR',
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
      onFocusChange: (focused) => setState(() => _focused = focused),
      onPressed: widget.onPressed,
      child: Text('시작하기', semanticsLabel: widget.semanticLabel),
    ),
  );
}
