import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

/// Local UI states only; this screen does not record or synthesize speech.
class AccessibilityPreview extends StatefulWidget {
  const AccessibilityPreview({super.key});

  @override
  State<AccessibilityPreview> createState() => _AccessibilityPreviewState();
}

class _AccessibilityPreviewState extends State<AccessibilityPreview> {
  bool _captionExample = false;
  bool _speechExample = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const DesktopPageHeader(
        title: '접근성 모드',
        subtitle: '자막과 음성으로 화면을 더 쉽게 이용할 수 있도록 준비하고 있어요.',
        actions: [
          DesktopBadge(
            '임시 화면',
            background: DesktopColors.accessibilitySoft,
            dot: DesktopColors.accessibility,
            foreground: DesktopColors.accessibilityDark,
          ),
        ],
      ),
      const SizedBox(height: 16),
      _FeatureCard(
        icon: Icons.subtitles_outlined,
        title: '음성 자막',
        subtitle: '청각장애인을 위해 들리는 말을 자막으로 보여주는 기능이에요.',
        enabled: _captionExample,
        onChanged: (value) => setState(() => _captionExample = value),
        status: _captionExample ? '자막 표시 상태 · 예시' : '꺼짐 · 예시',
        example: _captionExample
            ? '이 마을에 손님이 온 건 오랜만이라네.'
            : '켜면 자막이 표시되는 모습을 볼 수 있어요.',
      ),
      const SizedBox(height: 16),
      _FeatureCard(
        icon: Icons.volume_up_outlined,
        title: '번역문 음성 읽기 (TTS)',
        subtitle: '시각장애인을 위해 번역된 문장을 소리로 읽어주는 기능이에요.',
        enabled: _speechExample,
        onChanged: (value) => setState(() => _speechExample = value),
        status: _speechExample ? '읽는 중 상태 · 예시' : '꺼짐 · 예시',
        example: _speechExample
            ? '환영합니다, 모험가님!'
            : '켜면 읽고 있는 문장이 표시되는 모습을 볼 수 있어요.',
      ),
      const SizedBox(height: 16),
      const Text(
        '화면 상태만 보여주는 예시예요. 음성 인식과 음성 읽기는 아직 연결되지 않아 실제로 듣거나 소리를 내지 않아요.',
        style: TextStyle(fontSize: 12, color: DesktopColors.textSecondary),
      ),
    ],
  );
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onChanged,
    required this.status,
    required this.example,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool enabled;
  final ValueChanged<bool> onChanged;
  final String status;
  final String example;

  @override
  Widget build(BuildContext context) => DesktopCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: DesktopColors.accessibilitySoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                icon,
                size: 19,
                color: DesktopColors.accessibilityDark,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: DesktopColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            WindowsToggle(
              label: '$title 예시',
              value: enabled,
              onChanged: onChanged,
              color: DesktopColors.accessibility,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: DesktopColors.background,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                status,
                style: const TextStyle(
                  fontSize: 12,
                  color: DesktopColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                example,
                style: TextStyle(
                  fontSize: enabled ? 16 : 14,
                  fontWeight: enabled ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
