import 'package:albino_client/core/theme/app_buttons.dart';
import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_gradients.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/features/translator/desktop_icons.dart';
import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:flutter/material.dart';

/// Windows desktop home based on the Figma mode selection screen.
class HomeLanding extends StatelessWidget {
  const HomeLanding({
    required this.onPersonal,
    required this.onBroadcast,
    super.key,
  });

  final VoidCallback onPersonal;
  final VoidCallback onBroadcast;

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
              color: AppColors.textInverse,
            ),
          ),
          Text(
            '사용 목적에 맞는 모드를 선택하세요.',
            style: TextStyle(fontSize: 14, color: AppColors.textInverseMuted),
          ),
        ],
      ),
      const SizedBox(height: 14),
      LayoutBuilder(
        builder: (context, constraints) {
          const gap = 18.0;
          final columns = constraints.maxWidth >= 560 ? 2 : 1;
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
                  features: const [
                    '실시간 화면 번역 및 한국어 오버레이',
                    '선택 영역 번역',
                    '문맥 기반 AI 번역',
                    '번역문 음성으로 듣기',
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
                  features: const ['자체 방송 기능 준비 중', '세부 기능은 추후 확정'],
                  onPressed: onBroadcast,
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
          borderRadius: BorderRadius.circular(23),
        ),
        child: const Row(
          children: [
            _Dot(size: 8, color: AppColors.textTertiary),
            SizedBox(width: 9),
            Expanded(
              child: Text(
                '개발 중 · 번역 서버와 방송 기능은 아직 연결되지 않았어요',
                style: TextStyle(
                  fontSize: 12,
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
      gradient: AppGradients.primary,
      borderRadius: BorderRadius.circular(AppRadius.card),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.textInverse.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Dot(size: 6, color: AppColors.lavender),
              SizedBox(width: 7),
              Text(
                '실시간 AI 번역 · WINDOWS',
                style: TextStyle(
                  fontSize: 12,
                  height: 17 / 12,
                  color: AppColors.textInverse,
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
            color: AppColors.textInverse,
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
    required this.features,
    required this.onPressed,
  });

  final String title;
  final String description;
  final DesktopIconShape icon;
  final List<String> features;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ReadingGroup(child: _card());

  Widget _card() => Container(
    height: 374,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppRadius.card),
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
              gradient: AppGradients.icon,
              borderRadius: BorderRadius.circular(AppRadius.medium),
            ),
            child: DesktopIcon(
              icon,
              size: 26,
              strokeWidth: 1.9,
              color: AppColors.textInverse,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(title, style: const TextStyle(fontSize: 22, height: 31 / 22)),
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
                const _Dot(size: 5, color: DesktopColors.personal),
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
        _StartButton(semanticLabel: '$title 시작하기', onPressed: onPressed),
      ],
    ),
  );
}

/// Shows the Figma focus ring only while the button has keyboard focus.
class _StartButton extends StatefulWidget {
  const _StartButton({required this.semanticLabel, required this.onPressed});

  final String semanticLabel;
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
        color: _focused ? DesktopColors.personal : Colors.transparent,
        width: 2,
      ),
      borderRadius: BorderRadius.circular(24),
    ),
    child: FilledButton(
      style: AppButtons.primary(minimumSize: const Size.fromHeight(40)),
      onFocusChange: (focused) => setState(() => _focused = focused),
      onPressed: widget.onPressed,
      child: Text('시작하기', semanticsLabel: widget.semanticLabel),
    ),
  );
}
