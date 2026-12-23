import 'package:albino_client/features/translator/desktop_icons.dart';
import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:flutter/material.dart';

/// Temporary presentation until the in-app broadcasting scope is defined.
class BroadcastPreview extends StatelessWidget {
  const BroadcastPreview({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const DesktopPageHeader(
        title: '방송 모드',
        subtitle: '알비노 안에서 사용할 방송 기능을 준비하고 있어요.',
        actions: [
          DesktopBadge(
            '임시 화면',
            background: DesktopColors.broadcastSoft,
            dot: DesktopColors.broadcast,
            foreground: DesktopColors.broadcastDark,
          ),
        ],
      ),
      const SizedBox(height: 16),
      DesktopCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: DesktopColors.broadcastSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const DesktopIcon(
                    DesktopIconShape.broadcast,
                    color: DesktopColors.broadcastDark,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    '방송 화면',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              constraints: const BoxConstraints(minHeight: 320),
              padding: const EdgeInsets.all(24),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xff222a38),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '방송 기능을 준비하고 있어요',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    '상세 기능과 화면 구성은 추후 확정됩니다.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: Color(0xffc9cedb)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              '방송 기능은 아직 연결되지 않았어요.',
              style: TextStyle(
                fontSize: 12,
                color: DesktopColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
