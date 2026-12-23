import 'dart:async';

import 'package:albino_client/features/overlay/overlay_style.dart';
import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

/// Text size and contrast of the real translation overlay, applied at once.
class OverlayStyleSection extends StatefulWidget {
  const OverlayStyleSection({super.key});

  @override
  State<OverlayStyleSection> createState() => _OverlayStyleSectionState();
}

class _OverlayStyleSectionState extends State<OverlayStyleSection> {
  final _style = OverlayStyleController();

  @override
  void initState() {
    super.initState();
    unawaited(_style.load());
  }

  @override
  void dispose() {
    _style.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _style,
    builder: (_, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '번역 글자 보기',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        const Text(
          '실제 번역 화면에 바로 적용돼요. 옆 글자를 가리면 덜 커질 수 있어요. 앱을 닫으면 저장되지 않아요.',
          style: TextStyle(fontSize: 12, color: DesktopColors.textSecondary),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final size in OverlayTextSize.values) _sizeButton(size),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            const Expanded(
              child: Text(
                '고대비 글자',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
            ),
            WindowsToggle(
              label: '고대비 글자',
              value: _style.highContrast,
              onChanged: (value) => _style.update(highContrast: value),
            ),
          ],
        ),
        if (_style.errorCode != null) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: const Text(
              '번역 화면에는 적용하지 못했어요. 다시 선택해 주세요.',
              style: TextStyle(fontSize: 12, color: DesktopColors.danger),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _sizeButton(OverlayTextSize size) {
    final selected = _style.textSize == size;
    return DesktopSecondaryButton(
      label: size.label,
      selected: selected,
      background: selected ? WindowsColors.accentSoft : Colors.white,
      foreground: selected ? WindowsColors.accent : WindowsColors.text,
      borderColor: selected ? WindowsColors.accent : DesktopColors.borderStrong,
      onPressed: () => _style.update(textSize: size),
    );
  }
}
