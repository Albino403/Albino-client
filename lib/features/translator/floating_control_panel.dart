import 'package:albino_client/features/overlay/overlay_offset.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

/// The 360×464 floating control of the Figma WD-E frames.
class FloatingControlPanel extends StatelessWidget {
  const FloatingControlPanel({
    required this.paused,
    this.waiting = false,
    required this.original,
    required this.note,
    required this.target,
    required this.languages,
    this.sentences,
    this.latency,
    this.reused,
    required this.onSettings,
    required this.onOriginal,
    required this.speech,
    required this.onSpeech,
    this.onMove,
    required this.onPauseToggle,
    required this.onStop,
    this.onCollapse,
    this.onClose,
    this.onDrag,
    this.captions,
    this.errorNotice,
    super.key,
  });

  final bool paused;
  final bool waiting;
  final bool original;

  /// Marks an example. Null for a real translation.
  final String? note;
  final String target;
  final String languages;

  /// Null for a window that does not receive the results. An example shows
  /// only their number.
  final List<(String, String)>? sentences;
  final Duration? latency;
  final int? reused;
  final VoidCallback onSettings;
  final VoidCallback? onOriginal;

  /// Whether translations are read aloud.
  final bool speech;
  final VoidCallback onSpeech;

  /// Moves the translations over the target. The buttons are hidden when null.
  final ValueChanged<OverlayMove>? onMove;
  final VoidCallback? onPauseToggle;
  final VoidCallback? onStop;
  final VoidCallback? onCollapse;
  final VoidCallback? onClose;
  final VoidCallback? onDrag;

  /// Captions of the PC sound, or null when the sound is not translated.
  final Widget? captions;
  final Widget? errorNotice;

  static const _divider = Divider(height: 1, color: WindowsColors.border);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _header(),
      _divider,
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 12),
          child: _body(),
        ),
      ),
      _divider,
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 11, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: WindowsButton(
                paused ? '재개' : '일시정지',
                onPressed: onPauseToggle,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: WindowsButton(
                '번역 종료',
                kind: WindowsButtonKind.danger,
                onPressed: onStop,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _header() => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onPanStart: onDrag == null ? null : (_) => onDrag!(),
    child: SizedBox(
      height: 60,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            const Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '알비노',
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.35,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '실시간 화면 번역',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.3,
                      color: WindowsColors.faint,
                    ),
                  ),
                ],
              ),
            ),
            if (onCollapse != null) ...[
              WindowsButton('접기', width: 58, onPressed: onCollapse),
              const SizedBox(width: 10),
            ],
            WindowsButton('설정', width: 58, onPressed: onSettings),
            if (onClose != null) ...[
              const SizedBox(width: 6),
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
          ],
        ),
      ),
    ),
  );

  Widget _body() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (errorNotice != null) ...[errorNotice!, const SizedBox(height: 8)],
      Row(
        children: [
          FloatingStatusBadge(paused: paused, waiting: waiting, note: note),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              target,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            languages,
            style: const TextStyle(fontSize: 11, color: WindowsColors.faint),
          ),
        ],
      ),
      if (captions case final captions?) ...[
        const SizedBox(height: 12),
        captions,
      ],
      if (sentences case final sentences?) ...[
        const SizedBox(height: 12),
        Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: WindowsColors.surface,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              for (final (value, label) in [
                ('${sentences.length}', note == null ? '번역 문장' : '예시 문장'),
                (
                  latency == null ? '—' : '${latency!.inMilliseconds}ms',
                  '평균 지연',
                ),
                ('${reused ?? '—'}', '캐시 재사용'),
              ])
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        value,
                        style: const TextStyle(
                          fontSize: 17,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        label,
                        style: const TextStyle(
                          fontSize: 10,
                          height: 1.4,
                          color: WindowsColors.faint,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 16),
      _toggle(
        '원본 보기',
        '번역 레이어를 잠깐 숨겨요',
        original,
        onOriginal == null ? null : (_) => onOriginal!(),
      ),
      const SizedBox(height: 14),
      _toggle('음성으로 듣기', '번역문을 소리로 읽어요', speech, (_) => onSpeech()),
      if (onMove case final onMove?) ...[
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(child: _label('번역 위치', '조금씩 옮겨요')),
            for (final move in OverlayMove.values)
              IconButton(
                tooltip: move.label,
                onPressed: () => onMove(move),
                icon: Icon(_moveIcon(move), size: 18),
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                padding: EdgeInsets.zero,
              ),
          ],
        ),
      ],
      const SizedBox(height: 15),
      Text(
        paused
            ? '새 번역은 잠시 멈췄어요.'
            : original
            ? '원본 화면을 보고 있어요.'
            : captions != null && sentences == null
            ? '자막은 이 창에 표시돼요.'
            : '번역 결과는 원문 위치에 표시돼요.',
        style: TextStyle(
          fontSize: 12,
          height: 1.4,
          color: paused ? WindowsColors.warning : WindowsColors.muted,
        ),
      ),
      if (sentences case final sentences? when note == null) ...[
        const SizedBox(height: 15),
        const Text(
          '최근 번역 결과',
          style: TextStyle(
            fontSize: 12,
            height: 1.4,
            color: WindowsColors.muted,
          ),
        ),
        const SizedBox(height: 9),
        for (final (index, (source, translated)) in sentences.take(3).indexed)
          Container(
            height: 28,
            margin: EdgeInsets.only(top: index == 0 ? 0 : 6),
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              color: WindowsColors.surface,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    source,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      color: WindowsColors.faint,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    translated,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ],
  );

  Widget _toggle(
    String title,
    String detail,
    bool value,
    ValueChanged<bool>? onChanged,
  ) => Row(
    children: [
      Expanded(child: _label(title, detail)),
      WindowsToggle(label: title, value: value, onChanged: onChanged),
    ],
  );

  Widget _label(String title, String detail) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(
          fontSize: 13,
          height: 1.4,
          fontWeight: FontWeight.w700,
        ),
      ),
      Text(
        detail,
        style: const TextStyle(
          fontSize: 11,
          height: 1.45,
          color: WindowsColors.faint,
        ),
      ),
    ],
  );

  static IconData _moveIcon(OverlayMove move) => switch (move) {
    OverlayMove.up => Icons.keyboard_arrow_up,
    OverlayMove.down => Icons.keyboard_arrow_down,
    OverlayMove.left => Icons.keyboard_arrow_left,
    OverlayMove.right => Icons.keyboard_arrow_right,
    OverlayMove.reset => Icons.restart_alt,
  };
}

class FloatingStatusBadge extends StatelessWidget {
  const FloatingStatusBadge({
    required this.paused,
    this.waiting = false,
    required this.note,
    super.key,
  });

  final bool paused;
  final bool waiting;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final suffix = note == null ? '' : ' · $note';
    return paused
        ? WindowsBadge.warning('일시정지$suffix')
        : waiting
        ? WindowsBadge.warning('표시 대기$suffix')
        : WindowsBadge.running('번역 중$suffix');
  }
}

/// The collapsed 360×56 form of the floating control (WD-E03).
class FloatingControlBar extends StatelessWidget {
  const FloatingControlBar({
    required this.paused,
    this.waiting = false,
    required this.original,
    required this.note,
    required this.target,
    required this.onOriginal,
    required this.onPauseToggle,
    required this.onExpand,
    this.onDrag,
    super.key,
  });

  final bool paused;
  final bool waiting;
  final bool original;
  final String? note;
  final String target;
  final VoidCallback? onOriginal;
  final VoidCallback? onPauseToggle;
  final VoidCallback onExpand;
  final VoidCallback? onDrag;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onPanStart: onDrag == null ? null : (_) => onDrag!(),
    child: SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.only(left: 12, right: 8),
        child: Row(
          children: [
            FloatingStatusBadge(paused: paused, waiting: waiting, note: note),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                target,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _action(
              '원본',
              onOriginal,
              original ? WindowsColors.accent : WindowsColors.muted,
            ),
            _action(paused ? '재개' : '일시정지', onPauseToggle, WindowsColors.text),
            _action('펼치기', onExpand, WindowsColors.accent),
          ],
        ),
      ),
    ),
  );

  Widget _action(String label, VoidCallback? onPressed, Color color) =>
      TextButton(
        style: TextButton.styleFrom(
          foregroundColor: color,
          minimumSize: const Size(0, 32),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: const TextStyle(fontFamily: 'Noto Sans KR', fontSize: 11),
        ),
        onPressed: onPressed,
        child: Text(label),
      );
}
