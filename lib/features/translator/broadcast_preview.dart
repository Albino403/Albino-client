import 'package:albino_client/features/translator/broadcast_status.dart';
import 'package:albino_client/features/translator/desktop_icons.dart';
import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:albino_client/features/translator/overlay_examples.dart';
import 'package:albino_client/features/translator/translation_preview.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

/// Design draft of in-app broadcasting, based on client issues #44 to #48.
///
/// Figma only has an OBS based frame, so its layout is not used here. This
/// widget keeps local UI state: it never captures, records or sends anything,
/// and the stream key stays in its text field until the page is left.
class BroadcastPreview extends StatefulWidget {
  const BroadcastPreview({this.showStateExamples = false, super.key});

  /// Development-only switch that reaches states a user cannot trigger yet.
  final bool showStateExamples;

  @override
  State<BroadcastPreview> createState() => _BroadcastPreviewState();
}

class _BroadcastPreviewState extends State<BroadcastPreview> {
  static const _windows = ['게임 창 · 예시', '동영상 창 · 예시'];
  static const _monitors = ['모니터 1 · 예시', '모니터 2 · 예시'];
  static const _qualities = [
    '1080p · 30fps · 6000 kbps',
    '720p · 30fps · 4500 kbps',
  ];

  final _address = TextEditingController(
    text: BroadcastPlatform.youtube.address,
  );
  final _key = TextEditingController();
  BroadcastPlatform _platform = BroadcastPlatform.youtube;
  bool _monitor = false;
  String? _source;
  String? _quality;
  // The issues do not decide the initial values; off promises the least.
  bool _captions = false;
  bool _microphone = false;
  List<String> _missing = const [];

  /// Null while preparing.
  BroadcastPhase? _phase;

  @override
  void dispose() {
    _address.dispose();
    _key.dispose();
    super.dispose();
  }

  void _selectPlatform(BroadcastPlatform platform) => setState(() {
    if (platform == _platform) return;
    _platform = platform;
    _address.text = platform.address;
    // A key belongs to one platform.
    _key.clear();
    _missing = const [];
  });

  void _start() {
    final address = _address.text.trim();
    final missing = [
      if (_source == null) '방송할 화면',
      if (!address.startsWith('rtmp://') && !address.startsWith('rtmps://'))
        '송출 주소',
      if (_key.text.trim().isEmpty) '스트림 키',
      if (_quality == null) '화질',
    ];
    setState(() {
      _missing = missing;
      if (missing.isEmpty) _phase = BroadcastPhase.live;
    });
  }

  void _show(BroadcastPhase? phase) => setState(() {
    _phase = phase;
    _missing = const [];
  });

  @override
  Widget build(BuildContext context) {
    final phase = _phase;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DesktopPageHeader(
          title: '방송 모드',
          subtitle: '선택한 화면에 번역 자막을 넣어 유튜브·치지직으로 방송하는 화면이에요.',
          actions: [
            if (phase == null)
              const DesktopBadge('디자인 초안')
            else
              Semantics(liveRegion: true, child: _phaseBadge(phase)),
          ],
        ),
        const SizedBox(height: 12),
        _Notice(
          phase == null
              ? '아직 실제 송출 기능과 연결되지 않았어요. 방송 시작을 눌러도 예시 화면만 열려요.'
              : '예시 화면이에요. 실제 방송은 시작되지 않았고 시청자에게 아무것도 보이지 않아요.',
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final side = phase == null ? _settingsCard() : _statusCard(phase);
            if (width < 820) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _screenCard(width),
                  const SizedBox(height: 16),
                  side,
                ],
              );
            }
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _screenCard(width - 358)),
                  const SizedBox(width: 18),
                  SizedBox(width: 340, child: side),
                ],
              ),
            );
          },
        ),
        if (widget.showStateExamples) ...[
          const SizedBox(height: 14),
          const Text(
            '개발 진단 · 상태 예시',
            style: TextStyle(fontSize: 12, color: DesktopColors.textSecondary),
          ),
          const SizedBox(height: 6),
          ExampleTabs(
            labels: [
              '방송 준비',
              for (final phase in BroadcastPhase.values) phase.label,
            ],
            selected: phase == null ? 0 : phase.index + 1,
            onSelected: (index) =>
                _show(index == 0 ? null : BroadcastPhase.values[index - 1]),
          ),
        ],
      ],
    );
  }

  Widget _screenCard(double width) {
    final preparing = _phase == null;
    // Slightly taller than 16:9 so the example labels keep a margin.
    final size = Size(width - 2, (width - 2) * .6);
    return DesktopCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: _CardTitle(preparing ? '방송할 화면' : '방송 화면 미리보기'),
                ),
                const DesktopBadge('예시 화면'),
              ],
            ),
          ),
          if (preparing) _sourcePicker(),
          if (preparing && _source == null)
            Container(
              height: size.height - 16,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: DesktopColors.background,
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.all(16),
              child: const Text(
                '방송할 창이나 모니터를 선택하면 미리보기가 표시돼요.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: DesktopColors.textSecondary,
                ),
              ),
            )
          else
            TranslationPreview(size: size, showOriginal: !_captions),
        ],
      ),
    );
  }

  Widget _sourcePicker() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _options([
          for (final (label, monitor) in [('창', false), ('모니터', true)])
            (
              label,
              _monitor == monitor,
              () => setState(() {
                if (_monitor != monitor) _source = null;
                _monitor = monitor;
              }),
            ),
        ]),
        const SizedBox(height: 10),
        Text(
          _monitor ? '방송할 모니터' : '방송할 창',
          style: const TextStyle(
            fontSize: 12,
            color: DesktopColors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        _options([
          for (final name in _monitor ? _monitors : _windows)
            (name, _source == name, () => setState(() => _source = name)),
        ]),
      ],
    ),
  );

  Widget _options(List<(String, bool, VoidCallback)> options) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (label, selected, onPressed) in options)
        DesktopSecondaryButton(
          label: label,
          selected: selected,
          padding: 14,
          background: selected ? DesktopColors.broadcastSoft : Colors.white,
          foreground: selected
              ? DesktopColors.broadcastDark
              : DesktopColors.text,
          borderColor: selected
              ? DesktopColors.broadcast
              : DesktopColors.borderStrong,
          onPressed: onPressed,
        ),
    ],
  );

  Widget _settingsCard() => DesktopCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _CardTitle('방송 설정'),
        const SizedBox(height: 10),
        _options([
          for (final platform in BroadcastPlatform.values)
            (
              platform.label,
              _platform == platform,
              () => _selectPlatform(platform),
            ),
        ]),
        const SizedBox(height: 12),
        _label('송출 주소'),
        _input(
          key: const ValueKey('broadcast-address'),
          label: '송출 주소',
          controller: _address,
          hint: _platform.addressHint,
        ),
        const SizedBox(height: 10),
        _label('스트림 키'),
        _input(
          key: const ValueKey('broadcast-key'),
          label: '스트림 키',
          controller: _key,
          hint: '실제 키 대신 아무 글자나 입력해 보세요',
          secret: true,
        ),
        const SizedBox(height: 4),
        const Text(
          '저장하거나 전송하지 않고, 이 화면을 나가면 지워져요.',
          style: TextStyle(fontSize: 12, color: DesktopColors.textSecondary),
        ),
        const SizedBox(height: 10),
        _label('화질'),
        _qualityField(),
        const SizedBox(height: 12),
        _toggle('번역 자막 넣기', _captions, (value) => _captions = value),
        const SizedBox(height: 10),
        _toggle('마이크 켜기', _microphone, (value) => _microphone = value),
        const SizedBox(height: 10),
        const Text(
          '화질, 자막, 마이크의 기본값은 아직 정해지지 않았어요.',
          style: TextStyle(fontSize: 12, color: DesktopColors.textSecondary),
        ),
        const SizedBox(height: 12),
        if (_missing.isNotEmpty) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              '확인이 필요해요: ${_missing.join(', ')}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: DesktopColors.broadcastDark,
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        _primary('방송 시작 · 예시', _start),
      ],
    ),
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, color: DesktopColors.textSecondary),
    ),
  );

  Widget _input({
    required Key key,
    required String label,
    required TextEditingController controller,
    required String hint,
    bool secret = false,
  }) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: color),
      gapPadding: 0,
    );
    return Semantics(
      label: label,
      child: TextField(
        key: key,
        controller: controller,
        obscureText: secret,
        autocorrect: !secret,
        enableSuggestions: !secret,
        style: const TextStyle(fontSize: 13, color: DesktopColors.text),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(
            fontSize: 13,
            color: DesktopColors.textSecondary,
          ),
          isDense: true,
          constraints: const BoxConstraints(maxHeight: 36),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
          enabledBorder: border(DesktopColors.borderStrong),
          focusedBorder: border(DesktopColors.broadcast),
        ),
      ),
    );
  }

  Widget _qualityField() => Container(
    height: 36,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: BoxDecoration(
      border: Border.all(color: DesktopColors.borderStrong),
      borderRadius: BorderRadius.circular(8),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        key: const ValueKey('broadcast-quality'),
        value: _quality,
        isExpanded: true,
        isDense: true,
        style: const TextStyle(
          fontFamily: 'Noto Sans KR',
          fontSize: 13,
          color: DesktopColors.text,
        ),
        hint: const Text(
          '화질을 선택하세요',
          style: TextStyle(fontSize: 13, color: DesktopColors.textSecondary),
        ),
        items: [
          for (final quality in _qualities)
            DropdownMenuItem(value: quality, child: Text(quality)),
        ],
        onChanged: (value) => setState(() => _quality = value),
      ),
    ),
  );

  Widget _toggle(String label, bool value, ValueChanged<bool> onChanged) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
      ),
      WindowsToggle(
        label: label,
        value: value,
        color: DesktopColors.broadcast,
        onChanged: (value) => setState(() => onChanged(value)),
      ),
    ],
  );

  Widget _primary(String label, VoidCallback onPressed) => FilledButton(
    key: const ValueKey('broadcast-primary'),
    style: FilledButton.styleFrom(
      backgroundColor: DesktopColors.broadcast,
      // Figma uses dark text on the red and green buttons.
      foregroundColor: DesktopColors.text,
      minimumSize: const Size(0, 40),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    onPressed: onPressed,
    child: Text(label),
  );

  Widget _statusCard(BroadcastPhase phase) => DesktopCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _CardTitle('방송 상태 · 예시'),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: phase.failed
                    ? DesktopColors.broadcastSoft
                    : DesktopColors.background,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    phase.title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    phase.detail,
                    style: const TextStyle(
                      fontSize: 12,
                      color: DesktopColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            for (final (label, value) in [
              ('화면', _source ?? '선택 안 함'),
              ('플랫폼', _platform.label),
              ('화질', _quality ?? '선택 안 함'),
              ('번역 자막', _captions ? '켜짐' : '꺼짐'),
              ('마이크', _microphone ? '켜짐' : '꺼짐'),
            ])
              _row(label, value),
            const Divider(height: 20, color: DesktopColors.border),
            const Text(
              '송출 정보 · 표시 항목 미정',
              style: TextStyle(
                fontSize: 12,
                color: DesktopColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            for (final label in ['비트레이트', 'fps', '끊김 수']) _row(label, '—'),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: _actions(phase),
        ),
      ],
    ),
  );

  Widget _actions(BroadcastPhase phase) {
    Widget back(String label) => DesktopSecondaryButton(
      key: const ValueKey('broadcast-stop'),
      label: label,
      borderColor: phase.failed
          ? DesktopColors.borderStrong
          : DesktopColors.danger,
      onPressed: () => _show(null),
    );
    return switch (phase) {
      BroadcastPhase.connecting => back('연결 취소'),
      BroadcastPhase.live || BroadcastPhase.reconnecting => back('방송 중지'),
      BroadcastPhase.networkLost => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _primary('다시 연결 · 예시', () => _show(BroadcastPhase.reconnecting)),
          const SizedBox(height: 8),
          back('방송 설정으로 돌아가기'),
        ],
      ),
      BroadcastPhase.invalidKey ||
      BroadcastPhase.noEncoder => back('방송 설정으로 돌아가기'),
    };
  }

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        SizedBox(
          width: 76,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: DesktopColors.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    ),
  );

  Widget _phaseBadge(BroadcastPhase phase) {
    final label = '${phase.label} · 예시';
    return switch (phase) {
      BroadcastPhase.connecting => DesktopBadge(label),
      BroadcastPhase.reconnecting => DesktopBadge(
        label,
        background: WindowsColors.warningSoft,
        dot: WindowsColors.warning,
        foreground: DesktopColors.text,
      ),
      _ => DesktopBadge(
        label,
        background: DesktopColors.broadcastSoft,
        dot: DesktopColors.broadcast,
        foreground: DesktopColors.broadcastDark,
      ),
    };
  }
}

class _CardTitle extends StatelessWidget {
  const _CardTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 31,
        height: 31,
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
      Flexible(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 18,
            height: 26 / 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
    decoration: BoxDecoration(
      color: WindowsColors.warningSoft,
      borderRadius: BorderRadius.circular(9),
    ),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
    ),
  );
}
