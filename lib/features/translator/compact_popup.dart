import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/translator/desktop_style.dart';
import 'package:flutter/material.dart';

/// Compact controls styled after the Figma popup states.
class CompactPopup extends StatelessWidget {
  const CompactPopup({
    required this.state,
    required this.busy,
    required this.original,
    required this.onPause,
    required this.onResume,
    required this.onStop,
    required this.onOriginal,
    this.onClose,
    this.onDrag,
    required this.source,
    required this.mode,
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
  final bool busy, original;
  final VoidCallback onPause, onResume, onStop, onOriginal;
  final VoidCallback? onClose, onDrag;
  final String source;
  final String mode;
  final bool hasRegion;
  final ValueChanged<String> onSourceChanged;
  final ValueChanged<String> onModeChanged;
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
      textTheme: Theme.of(context).textTheme.apply(
        fontFamily: 'Noto Sans KR',
        bodyColor: const Color(0xff171b27),
        displayColor: const Color(0xff171b27),
      ),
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
      body: SafeArea(
        child: Column(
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
                child: active ? _running() : _beforeStart(),
              ),
            ),
            const Divider(height: 1, color: DesktopStyle.border),
            ColoredBox(
              color: const Color(0xfff6f7fb),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: active
                    ? Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: busy
                                  ? null
                                  : state == TranslationState.paused
                                  ? onResume
                                  : onPause,
                              child: Text(
                                state == TranslationState.paused
                                    ? '재개'
                                    : '일시정지',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.red.shade700,
                                side: BorderSide(color: Colors.red.shade300),
                              ),
                              onPressed: busy ? null : onStop,
                              child: const Text('번역 끄기'),
                            ),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          const Expanded(
                            child: Text(
                              '테스트 모드',
                              style: TextStyle(
                                fontSize: 11,
                                color: DesktopStyle.muted,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: onCancel,
                            child: const Text('취소'),
                          ),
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
        ),
      ),
    ),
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
              for (final value in const ['화면 글자', '영상 자막', '둘 다'])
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
                          value,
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
      _ToggleRow(
        title: '영역 직접 지정',
        subtitle: '드래그한 영역 안의 글자만 번역해요',
        value: hasRegion,
        onChanged: onRegionChanged,
      ),
      const SizedBox(height: 9),
      const _Hint('보이는 화면만 잠깐 분석하고, 저장하지 않아요.'),
    ],
  );

  Widget _running() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (errorNotice != null) ...[errorNotice!, const SizedBox(height: 8)],
      Align(
        alignment: Alignment.centerLeft,
        child: _Hint(
          state == TranslationState.paused ? '일시정지' : '● 번역 중 · 테스트',
        ),
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xfff1f2f7),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            for (final metric in const [
              ('2', '예시 문장'),
              ('—', '평균 지연'),
              ('—', '캐시 재사용'),
            ])
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      metric.$1,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      metric.$2,
                      style: const TextStyle(
                        fontSize: 11,
                        color: DesktopStyle.muted,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      _ToggleRow(
        title: '원본 보기',
        subtitle: '잠깐 번역 레이어를 숨겨요',
        value: original,
        onChanged: busy ? null : (_) => onOriginal(),
      ),
      const SizedBox(height: 12),
      const _ToggleRow(
        title: '영상 자막',
        subtitle: '영상 음성을 하단 자막으로 보여줘요',
        value: false,
        onChanged: null,
      ),
      const SizedBox(height: 12),
      const _FieldLabel('방금 번역한 문장'),
      const SizedBox(height: 6),
      for (final pair in const [('Start Game', '게임 시작'), ('Settings', '설정')])
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xfff1f2f7),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    pair.$1,
                    style: const TextStyle(
                      fontSize: 11,
                      color: DesktopStyle.muted,
                    ),
                  ),
                ),
                Text(
                  pair.$2,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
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
      Semantics(
        label: title,
        toggled: value,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onChanged == null ? null : () => onChanged!(!value),
          child: Container(
            width: 40,
            height: 22,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: value ? const Color(0xff5755e7) : const Color(0xffcbd0da),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Align(
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 16,
                height: 16,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ),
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
