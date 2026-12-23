import 'package:albino_client/features/overlay/overlay_offset.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/settings/domain/translation_mode.dart';
import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:albino_client/features/translator/desktop_style.dart';
import 'package:albino_client/features/translator/floating_control_panel.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

/// Compact controls styled after the Figma popup states.
class CompactPopup extends StatelessWidget {
  const CompactPopup({
    required this.state,
    this.waiting = false,
    required this.busy,
    required this.original,
    required this.onPause,
    required this.onResume,
    required this.onStop,
    required this.onOriginal,
    required this.speech,
    required this.onSpeech,
    this.onMove,
    this.target,
    this.sentences,
    this.latency,
    this.reused,
    this.onCollapse,
    this.onClose,
    this.onDrag,
    required this.source,
    this.languages = '영어 → 한국어',
    required this.mode,
    this.captions,
    required this.hasRegion,
    required this.onSourceChanged,
    required this.onModeChanged,
    required this.onRegionChanged,
    required this.onSettings,
    required this.onStart,
    required this.onCancel,
    required this.errorNotice,
    super.key,
  });

  final TranslationState state;

  /// Whether translation runs but its result cannot be seen now.
  final bool waiting;
  final bool busy, original;
  final VoidCallback onPause, onResume, onStop, onOriginal;

  /// Whether translations are read aloud.
  final bool speech;
  final VoidCallback onSpeech;

  /// Moves the translations. Null in the main window, which hides them while
  /// it is in front.
  final ValueChanged<OverlayMove>? onMove;
  final String? target;

  /// Null when the results are not available to this window.
  final List<(String, String)>? sentences;
  final Duration? latency;
  final int? reused;
  final VoidCallback? onCollapse, onClose, onDrag;
  final String source;

  /// Source and target shown while translating.
  final String languages;
  final TranslationMode mode;

  /// Captions of the PC sound, or null when the sound is not translated.
  final Widget? captions;
  final bool hasRegion;
  final ValueChanged<String> onSourceChanged;
  final ValueChanged<TranslationMode> onModeChanged;
  final ValueChanged<bool> onRegionChanged;
  final VoidCallback onSettings;
  final VoidCallback onStart;
  final VoidCallback onCancel;
  final Widget? errorNotice;

  bool get active =>
      state == TranslationState.running || state == TranslationState.paused;

  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(
      textTheme: figmaTextTheme(context, color: const Color(0xff171b27)),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xff5755e7),
          foregroundColor: Colors.white,
          minimumSize: const Size(90, 38),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(
            fontFamily: 'Noto Sans KR',
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xff171b27),
          minimumSize: const Size(0, 38),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          side: const BorderSide(color: Color(0xffd2d5df)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xff5f6676),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(fontFamily: 'Noto Sans KR', fontSize: 13),
        ),
      ),
    ),
    child: Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(child: active ? _running() : _idle()),
    ),
  );

  Widget _running() => FloatingControlPanel(
    paused: state == TranslationState.paused,
    waiting: waiting,
    original: original,
    note: null,
    target: target ?? '선택한 창',
    languages: languages,
    sentences: sentences,
    latency: latency,
    reused: reused,
    onSettings: onSettings,
    onOriginal: busy || !mode.usesScreen ? null : onOriginal,
    speech: speech,
    onSpeech: onSpeech,
    onMove: onMove,
    onPauseToggle: busy
        ? null
        : state == TranslationState.paused
        ? onResume
        : onPause,
    onStop: busy ? null : onStop,
    onCollapse: onCollapse,
    onClose: onClose,
    onDrag: onDrag,
    captions: captions,
    errorNotice: errorNotice,
  );

  Widget _idle() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: 59,
        child: GestureDetector(
          onPanStart: onDrag == null ? null : (_) => onDrag!(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Image.asset(
                  'assets/images/albino_logo.png',
                  width: 28,
                  height: 28,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '알비노',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '실시간 화면 번역',
                        style: TextStyle(
                          fontSize: 11,
                          color: DesktopStyle.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    backgroundColor: const Color(0xfff1f2f7),
                    foregroundColor: const Color(0xff5f6676),
                    minimumSize: const Size(44, 24),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(
                      fontFamily: 'Noto Sans KR',
                      fontSize: 12,
                    ),
                  ),
                  onPressed: onSettings,
                  child: const Text('설정'),
                ),
                if (onClose != null)
                  IconButton(
                    tooltip: '작은 창 닫기',
                    onPressed: onClose,
                    icon: const Icon(Icons.close, size: 16),
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 28,
                    ),
                    padding: EdgeInsets.zero,
                  ),
              ],
            ),
          ),
        ),
      ),
      const Divider(height: 1, color: DesktopStyle.border),
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: _beforeStart(),
        ),
      ),
      const Divider(height: 1, color: DesktopStyle.border),
      ColoredBox(
        color: const Color(0xfff6f7fb),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              const Spacer(),
              TextButton(onPressed: onCancel, child: const Text('취소')),
              const SizedBox(width: 6),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xff5755e7),
                ),
                onPressed: busy ? null : onStart,
                child: const Text('번역 시작'),
              ),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _beforeStart() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        '이 탭의 외국어를 원래 자리에서 한국어로 바꿔 보여드려요.',
        style: TextStyle(fontSize: 13, height: 1.4, color: DesktopStyle.muted),
      ),
      if (errorNotice != null) ...[const SizedBox(height: 8), errorNotice!],
      const SizedBox(height: 14),
      const _FieldLabel('원본 언어'),
      const SizedBox(height: 5),
      _FieldBox(
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: source,
            isExpanded: true,
            isDense: true,
            style: const TextStyle(
              fontFamily: 'Noto Sans KR',
              fontSize: 13,
              color: Color(0xff171b27),
            ),
            icon: const SizedBox.shrink(),
            items: const ['자동 감지 · 영어', '영어']
                .map(
                  (value) => DropdownMenuItem(value: value, child: Text(value)),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) onSourceChanged(value);
            },
          ),
        ),
      ),
      const SizedBox(height: 12),
      const _FieldLabel('대상 언어'),
      const SizedBox(height: 5),
      const _FieldBox(child: Text('한국어', style: TextStyle(fontSize: 13))),
      const SizedBox(height: 12),
      const _FieldLabel('번역 대상'),
      const SizedBox(height: 5),
      SizedBox(
        height: 32,
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: const Color(0xfff1f2f7),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            children: [
              for (final value in TranslationMode.values)
                Expanded(
                  child: Material(
                    color: mode == value ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(7),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(7),
                      onTap: () => onModeChanged(value),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          value.label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: mode == value
                                ? FontWeight.w700
                                : FontWeight.w400,
                            color: mode == value
                                ? DesktopStyle.ink
                                : DesktopStyle.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      if (mode.usesScreen) ...[
        _ToggleRow(
          title: '영역 직접 지정',
          subtitle: '드래그한 영역 안의 글자만 번역해요',
          value: hasRegion,
          onChanged: onRegionChanged,
        ),
        const SizedBox(height: 12),
        _ToggleRow(
          title: '음성으로 듣기',
          subtitle: '번역문을 소리로 읽어요',
          value: speech,
          onChanged: (_) => onSpeech(),
        ),
        const SizedBox(height: 9),
        const _Hint('보이는 화면만 잠깐 분석하고, 저장하지 않아요.'),
      ],
      if (mode.usesAudio) ...[
        if (mode.usesScreen) const SizedBox(height: 9),
        const _Hint('영상 자막은 영어 음성만 번역해요. 소리는 저장하지 않아요.'),
      ],
    ],
  );
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: DesktopStyle.ink,
    ),
  );
}

class _FieldBox extends StatelessWidget {
  const _FieldBox({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    height: 34,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    alignment: Alignment.centerLeft,
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: DesktopStyle.border),
      borderRadius: BorderRadius.circular(9),
    ),
    child: child,
  );
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final String title, subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11, color: DesktopStyle.muted),
            ),
          ],
        ),
      ),
      WindowsToggle(label: title, value: value, onChanged: onChanged),
    ],
  );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: const Color(0xfff1f2f7),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      text,
      style: const TextStyle(fontSize: 11, color: DesktopStyle.muted),
    ),
  );
}
