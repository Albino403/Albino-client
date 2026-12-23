import 'dart:async';

import 'package:albino_client/features/overlay/overlay_style.dart';
import 'package:albino_client/features/speech/speech_reader.dart';
import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:albino_client/features/translator/overlay_examples.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

enum _Phase { off, waiting, active, paused, error }

/// Text of one feature for each [_Phase], in declaration order.
typedef _Feature = ({
  String title,
  String subtitle,
  IconData icon,
  List<String> statuses,
  List<String> messages,
});

/// Captions are local UI states; nothing is recorded. Speech uses a real voice.
/// Text size and contrast also apply to the translation overlay.
///
/// Figma has no detail frame for this mode. The feature list comes from the
/// home card and the caption box from the broadcast frame's subtitle preview.
class AccessibilityPreview extends StatefulWidget {
  const AccessibilityPreview({
    this.showStateExamples = false,
    this.speech,
    super.key,
  });

  /// Development-only switch that reaches states a user cannot trigger yet.
  final bool showStateExamples;

  /// Defaults to [SpeechReader.shared], which outlives this screen.
  final SpeechReader? speech;

  @override
  State<AccessibilityPreview> createState() => _AccessibilityPreviewState();
}

class _AccessibilityPreviewState extends State<AccessibilityPreview> {
  static const _Feature _captionFeature = (
    title: '음성 자막',
    subtitle: '청각장애인을 위해 들리는 말을 자막으로 보여줘요.',
    icon: Icons.subtitles_outlined,
    statuses: ['꺼짐', '소리 듣는 중', '자막 표시 중', '일시정지', '소리 오류'],
    messages: [
      '음성 자막을 켜면 여기에 표시돼요.',
      '소리를 듣고 있어요.',
      '이 마을에 손님이 온 건 오랜만이라네.',
      '자막을 잠시 멈췄어요.',
      '소리를 가져올 수 없어요. 소리 출력 장치를 확인해 주세요.',
    ],
  );
  static const _Feature _speechFeature = (
    title: '번역문 음성 읽기 (TTS)',
    subtitle: '시각장애인을 위해 번역된 문장을 소리로 읽어줘요.',
    icon: Icons.volume_up_outlined,
    statuses: ['꺼짐', '번역문 대기 중', '읽는 중', '일시정지', '재생 오류'],
    messages: [
      '음성 읽기를 켜면 읽고 있는 문장이 표시돼요.',
      '읽을 번역문을 기다리고 있어요.',
      '환영합니다, 모험가님!',
      '음성 읽기를 잠시 멈췄어요.',
      '음성을 재생할 수 없어요. 소리 출력 장치를 확인해 주세요.',
    ],
  );
  static const _captionSize = 20.0;

  _Phase _caption = _Phase.off;
  late final SpeechReader _speech = widget.speech ?? SpeechReader.shared;

  /// Development-only state shown instead of the real one.
  _Phase? _speechExample;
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
    listenable: Listenable.merge([_style, _speech]),
    builder: (_, _) => _page(),
  );

  Widget _page() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const DesktopPageHeader(
        title: '접근성 모드',
        subtitle: '자막과 음성으로 화면을 더 쉽게 이용할 수 있어요.',
        actions: [DesktopBadge('음성 자막 연결 전')],
      ),
      const SizedBox(height: 16),
      _pair(_captionCard(), _displayCard()),
      const SizedBox(height: 16),
      _pair(_speechCard(), _supportCard()),
      const SizedBox(height: 12),
      const Text(
        '음성 자막은 화면 상태만 보여주는 예시예요. 음성 읽기는 미리 듣기로 들어볼 수 있지만, 개인 번역의 번역문은 아직 연결되지 않아 읽지 않아요.',
        style: TextStyle(fontSize: 12, color: DesktopColors.textSecondary),
      ),
    ],
  );

  /// A wide card beside a 300px one, or stacked when there is no room.
  Widget _pair(Widget main, Widget side) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxWidth < 820
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [main, const SizedBox(height: 16), side],
          )
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: main),
                const SizedBox(width: 18),
                SizedBox(width: 300, child: side),
              ],
            ),
          ),
  );

  Widget _captionCard() => _FeatureCard(
    feature: _captionFeature,
    phase: _caption,
    showStateExamples: widget.showStateExamples,
    onChanged: (phase) => setState(() => _caption = phase),
    child: _captionBox(),
  );

  Widget _captionBox() {
    final caption = _caption == _Phase.active;
    return Container(
      constraints: const BoxConstraints(minHeight: 180),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xff222a38),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '자막 미리보기',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              Text(
                '영어 → 한국어',
                style: TextStyle(fontSize: 12, color: Color(0xffc9cedb)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: Container(
              key: const ValueKey('caption-box'),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: caption
                  ? BoxDecoration(
                      color: _style.highContrast
                          ? Colors.black
                          : const Color(0xff141824),
                      border: Border.all(
                        color: _style.highContrast
                            ? Colors.white
                            : Colors.transparent,
                        width: 2,
                      ),
                      borderRadius: BorderRadius.circular(6),
                    )
                  : null,
              child: Text(
                _captionFeature.messages[_caption.index],
                textAlign: TextAlign.center,
                style: caption
                    ? TextStyle(
                        fontSize: _captionSize * _style.textSize.scale,
                        fontWeight: FontWeight.w700,
                        color: _style.highContrast
                            ? const Color(0xffffe500)
                            : Colors.white,
                      )
                    : const TextStyle(fontSize: 14, color: Color(0xffc9cedb)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _speechCard() {
    final example = _speechExample;
    final phase = example ?? _Phase.values[_speech.phase.index];
    final message = switch (phase) {
      _Phase.active when example == null => _speech.current ?? '',
      _Phase.error
          when example == null &&
              _speech.errorCode == SpeechReader.voiceMissing =>
        '한국어 음성이 없어요. Windows 설정의 음성에서 한국어 음성을 추가해 주세요.',
      _ => _speechFeature.messages[phase.index],
    };
    return _FeatureCard(
      feature: _speechFeature,
      phase: phase,
      isExample: example != null,
      showStateExamples: widget.showStateExamples,
      onChanged: _changeSpeech,
      onExample: (phase) => setState(() => _speechExample = phase),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: DesktopColors.background,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                message,
                style: phase == _Phase.active
                    ? const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)
                    : const TextStyle(
                        fontSize: 14,
                        color: DesktopColors.textSecondary,
                      ),
              ),
            ),
            if (phase == _Phase.waiting && example == null) ...[
              const SizedBox(width: 12),
              DesktopSecondaryButton(
                label: '미리 듣기',
                onPressed: () => _speech.preview(_speechFeature.messages[2]),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _changeSpeech(_Phase phase) {
    setState(() => _speechExample = null);
    switch (phase) {
      case _Phase.off:
        unawaited(_speech.stop());
      case _Phase.paused:
        unawaited(_speech.pause());
      case _Phase.waiting || _Phase.active || _Phase.error:
        _speech.start();
    }
  }

  Widget _displayCard() => DesktopCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '자막 크기·고대비',
          style: TextStyle(
            fontSize: 16,
            height: 23 / 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          '자막 크기',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final size in OverlayTextSize.values) _sizeButton(size),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            const Expanded(
              child: Text(
                '고대비 자막',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
            ),
            WindowsToggle(
              label: '고대비 자막',
              value: _style.highContrast,
              color: DesktopColors.accessibility,
              onChanged: (value) => _style.update(highContrast: value),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          '게임 화면 위에 표시되는 번역에도 적용돼요. 옆 글자를 가리면 덜 커질 수 있어요. 앱을 닫으면 저장되지 않아요.',
          style: TextStyle(fontSize: 12, color: DesktopColors.textSecondary),
        ),
        if (_style.errorCode != null) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: const Text(
              '번역 화면에는 적용하지 못했어요. 다시 선택해 주세요.',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: DesktopColors.danger,
              ),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _sizeButton(OverlayTextSize size) {
    final selected = _style.textSize == size;
    return Semantics(
      selected: selected,
      child: DesktopSecondaryButton(
        label: size.label,
        padding: 13,
        background: selected ? DesktopColors.accessibilitySoft : Colors.white,
        foreground: selected
            ? DesktopColors.accessibilityDark
            : DesktopColors.text,
        borderColor: selected
            ? DesktopColors.accessibility
            : DesktopColors.borderStrong,
        onPressed: () => _style.update(textSize: size),
      ),
    );
  }

  Widget _supportCard() => const DesktopCard(
    padding: EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SupportItem(
          title: '화면낭독기 지원',
          detail: 'Windows 내레이터로 메뉴와 버튼을 읽을 수 있도록 준비하고 있어요.',
          status: '준비 중',
        ),
        SizedBox(height: 16),
        _SupportItem(
          title: '주요 효과음 인식',
          detail: '중요한 소리를 글자로 알려주는 기능이에요.',
          status: '추후 확장',
        ),
      ],
    ),
  );
}

class _SupportItem extends StatelessWidget {
  const _SupportItem({
    required this.title,
    required this.detail,
    required this.status,
  });

  final String title;
  final String detail;
  final String status;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
          DesktopBadge(status),
        ],
      ),
      const SizedBox(height: 4),
      Text(
        detail,
        style: const TextStyle(
          fontSize: 12,
          color: DesktopColors.textSecondary,
        ),
      ),
    ],
  );
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.feature,
    required this.phase,
    required this.showStateExamples,
    required this.onChanged,
    required this.child,
    this.isExample = true,
    this.onExample,
  });

  final _Feature feature;
  final _Phase phase;
  final bool showStateExamples;
  final ValueChanged<_Phase> onChanged;

  /// Whether the state is only shown, without a working feature behind it.
  final bool isExample;

  /// Shows a state of the development examples. Defaults to [onChanged].
  final ValueChanged<_Phase>? onExample;
  final Widget child;

  @override
  Widget build(BuildContext context) => DesktopCard(
    padding: const EdgeInsets.all(16),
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
                feature.icon,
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
                    feature.title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    feature.subtitle,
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
              label: feature.title,
              value: phase != _Phase.off,
              color: DesktopColors.accessibility,
              onChanged: (value) =>
                  onChanged(value ? _Phase.active : _Phase.off),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 40,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Semantics(liveRegion: true, child: _badge()),
              switch (phase) {
                _Phase.off => const SizedBox.shrink(),
                _Phase.waiting || _Phase.active => DesktopSecondaryButton(
                  label: '일시정지',
                  onPressed: () => onChanged(_Phase.paused),
                ),
                _Phase.paused => DesktopSecondaryButton(
                  label: '재개',
                  onPressed: () => onChanged(_Phase.active),
                ),
                _Phase.error => DesktopSecondaryButton(
                  label: '다시 시도',
                  onPressed: () => onChanged(_Phase.active),
                ),
              },
            ],
          ),
        ),
        const SizedBox(height: 12),
        child,
        if (showStateExamples) ...[
          const SizedBox(height: 12),
          const Text(
            '개발 진단 · 상태 예시',
            style: TextStyle(fontSize: 12, color: DesktopColors.textSecondary),
          ),
          const SizedBox(height: 6),
          ExampleTabs(
            labels: feature.statuses,
            selected: phase.index,
            onSelected: (index) =>
                (onExample ?? onChanged)(_Phase.values[index]),
          ),
        ],
      ],
    ),
  );

  Widget _badge() {
    final status = feature.statuses[phase.index];
    final label = isExample ? '$status · 예시' : status;
    return switch (phase) {
      _Phase.off || _Phase.waiting => DesktopBadge(label),
      _Phase.active => DesktopBadge(
        label,
        background: DesktopColors.accessibilitySoft,
        dot: DesktopColors.accessibility,
        foreground: DesktopColors.text,
      ),
      _Phase.paused => DesktopBadge(
        label,
        background: WindowsColors.warningSoft,
        dot: WindowsColors.warning,
        foreground: DesktopColors.text,
      ),
      _Phase.error => DesktopBadge(
        label,
        background: DesktopColors.broadcastSoft,
        dot: DesktopColors.danger,
        foreground: DesktopColors.broadcastDark,
      ),
    };
  }
}
