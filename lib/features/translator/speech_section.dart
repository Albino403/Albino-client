import 'dart:async';

import 'package:albino_client/features/speech/speech_reader.dart';
import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

String? _errorMessage(SpeechReader speech) => switch (speech.errorCode) {
  null => null,
  SpeechReader.voiceMissing => '한국어 음성이 없어요. Windows 설정의 음성에서 한국어 음성을 추가해 주세요.',
  _ => '음성을 재생할 수 없어요. 소리 출력 장치를 확인해 주세요.',
};

/// Turns reading translations aloud on and off in the personal mode.
class SpeechSection extends StatelessWidget {
  const SpeechSection({this.speech, super.key});

  /// Defaults to [SpeechReader.shared], which outlives this screen.
  final SpeechReader? speech;

  @override
  Widget build(BuildContext context) {
    final speech = this.speech ?? SpeechReader.shared;
    return ListenableBuilder(
      listenable: speech,
      builder: (context, _) => _card(context, speech),
    );
  }

  Widget _card(BuildContext context, SpeechReader speech) {
    final error = _errorMessage(speech);
    return DesktopCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: DesktopColors.personalSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.volume_up_outlined,
              size: 22,
              color: DesktopColors.personalDark,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '번역문 음성으로 듣기',
                  style: TextStyle(
                    fontSize: 14,
                    height: 20 / 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Semantics(
                  liveRegion: error != null,
                  child: Text(
                    error ??
                        (speech.isOn
                            ? '새로 번역된 문장을 소리로 읽어줘요.'
                            : '켜면 새로 번역된 문장을 소리로 읽어줘요.'),
                    style: TextStyle(
                      fontSize: 12,
                      height: 17 / 12,
                      color: error == null
                          ? DesktopColors.textSecondary
                          : DesktopColors.danger,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (error != null && speech.isOn) ...[
            const SizedBox(width: 12),
            DesktopSecondaryButton(label: '다시 시도', onPressed: speech.start),
          ],
          const SizedBox(width: 12),
          DesktopSecondaryButton(
            label: '음성 설정',
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => SpeechSettingsDialog(speech: speech),
            ),
          ),
          const SizedBox(width: 14),
          WindowsToggle(
            label: '번역문 음성으로 듣기',
            value: speech.isOn,
            color: DesktopColors.personal,
            onChanged: (value) =>
                value ? speech.start() : unawaited(speech.stop()),
          ),
        ],
      ),
    );
  }
}

class SpeechSettingsDialog extends StatelessWidget {
  const SpeechSettingsDialog({required this.speech, super.key});

  static const _example = '환영합니다, 모험가님!';

  final SpeechReader speech;

  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(
      context,
    ).copyWith(textTheme: figmaTextTheme(context, color: DesktopColors.text)),
    child: Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ListenableBuilder(
            listenable: speech,
            builder: (context, _) => _content(context),
          ),
        ),
      ),
    ),
  );

  Widget _content(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        namesRoute: true,
        child: const Text(
          '음성 설정',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
      ),
      const SizedBox(height: 4),
      const Text(
        '번역문을 읽어주는 소리를 조절해요. 앱을 닫으면 저장되지 않아요.',
        style: TextStyle(fontSize: 13, color: DesktopColors.textSecondary),
      ),
      const SizedBox(height: 22),
      const Text(
        '읽기 속도',
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [for (final speed in SpeechSpeed.values) _speed(speed)],
      ),
      const SizedBox(height: 22),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: DesktopColors.background,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _example,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '지금 속도로 예시 문장을 읽어요.',
                    style: TextStyle(
                      fontSize: 12,
                      color: DesktopColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            DesktopSecondaryButton(
              label: '미리 듣기',
              onPressed: () => speech.preview(_example),
            ),
          ],
        ),
      ),
      if (_errorMessage(speech) case final message?) ...[
        const SizedBox(height: 10),
        Semantics(
          liveRegion: true,
          child: Text(
            message,
            style: const TextStyle(fontSize: 12, color: DesktopColors.danger),
          ),
        ),
      ],
      const SizedBox(height: 22),
      Align(
        alignment: Alignment.centerRight,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: DesktopColors.personal,
            minimumSize: const Size(90, 40),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          onPressed: () => Navigator.pop(context),
          child: const Text('닫기'),
        ),
      ),
    ],
  );

  Widget _speed(SpeechSpeed speed) {
    final selected = speech.speed == speed;
    return DesktopSecondaryButton(
      label: speed.label,
      selected: selected,
      background: selected ? DesktopColors.personalSoft : Colors.white,
      foreground: selected ? DesktopColors.personalDark : DesktopColors.text,
      borderColor: selected
          ? DesktopColors.personal
          : DesktopColors.borderStrong,
      onPressed: () => speech.speed = speed,
    );
  }
}
