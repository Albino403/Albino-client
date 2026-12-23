import 'dart:async';

import 'package:albino_client/core/errors/app_exception.dart';
import 'package:albino_client/features/broadcast/broadcast_controller.dart';
import 'package:albino_client/features/broadcast/broadcast_status.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/translator/desktop_icons.dart';
import 'package:albino_client/features/translator/desktop_panels.dart';
import 'package:albino_client/features/translator/overlay_examples.dart';
import 'package:albino_client/features/translator/translation_preview.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

/// Settings, start and stop of a broadcast. (#48)
///
/// The layout is temporary: Figma only has an OBS based frame. The stream key
/// stays in its text field until the page is left.
class BroadcastScreen extends StatefulWidget {
  const BroadcastScreen({
    required this.controller,
    required this.loadTargets,
    this.showStateExamples = false,
    super.key,
  });

  /// Lives longer than this page, so a broadcast goes on without it.
  final BroadcastController controller;

  /// Lists the open windows and monitors.
  final Future<List<CaptureTarget>> Function() loadTargets;

  /// Development-only switch that shows every state without a broadcast.
  final bool showStateExamples;

  @override
  State<BroadcastScreen> createState() => _BroadcastScreenState();
}

class _BroadcastScreenState extends State<BroadcastScreen> {
  final _address = TextEditingController();
  final _key = TextEditingController();
  late BroadcastPlatform _platform;
  late BroadcastQuality _quality;
  late bool _captions;
  late bool _microphone;
  late bool _monitor;
  CaptureTarget? _source;
  List<CaptureTarget> _targets = const [];
  bool _loadingTargets = true;
  bool _targetsFailed = false;
  List<String> _missing = const [];

  /// A state shown for development while nothing is broadcast.
  BroadcastPhase? _example;

  BroadcastController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    final last = _controller.settings;
    _platform = last?.platform ?? BroadcastPlatform.youtube;
    _address.text = last?.address ?? _platform.address;
    _quality = last?.quality ?? BroadcastQuality.p1080f30;
    _captions = last?.captions ?? true;
    // Viewers must never hear the user by surprise.
    _microphone = last?.microphone ?? false;
    _source = last?.target;
    _monitor = _source?.kind == CaptureTargetKind.monitor;
    unawaited(_loadTargets());
  }

  @override
  void dispose() {
    _address.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _loadTargets() async {
    var targets = const <CaptureTarget>[];
    var failed = false;
    try {
      targets = await widget.loadTargets();
    } on AppException {
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _targets = targets;
      _targetsFailed = failed;
      _loadingTargets = false;
      // A window that closed meanwhile must not stay selected.
      _source = _find(_source?.handle);
    });
  }

  CaptureTarget? _find(int? handle) =>
      _targets.where((target) => target.handle == handle).firstOrNull;

  void _refreshTargets() {
    setState(() => _loadingTargets = true);
    unawaited(_loadTargets());
  }

  /// Windows names a monitor by its device, which says nothing to users.
  String _nameOf(CaptureTarget target) {
    if (target.kind == CaptureTargetKind.window) return target.title;
    final monitors = _targets.where((target) => target.kind.isMonitor).toList();
    final index = monitors.indexWhere((it) => it.handle == target.handle);
    return '모니터 ${index < 0 ? '' : index + 1}'
        '${target.isPrimary ? ' · 주 모니터' : ''}';
  }

  void _selectPlatform(BroadcastPlatform platform) => setState(() {
    if (platform == _platform) return;
    _platform = platform;
    _address.text = platform.address;
    // A key belongs to one platform.
    _key.clear();
    _missing = const [];
  });

  Future<void> _start() async {
    final address = _address.text.trim();
    final key = _key.text.trim();
    final source = _source;
    final missing = [
      if (source == null) '방송할 화면',
      if (!RegExp(r'^rtmps?://[^/\s]+/\S+$').hasMatch(address)) '송출 주소',
      if (key.isEmpty) '스트림 키',
    ];
    setState(() => _missing = missing);
    if (source == null || missing.isNotEmpty) return;
    await _controller.start(
      BroadcastSettings(
        target: source,
        platform: _platform,
        address: address,
        quality: _quality,
        captions: _captions,
        microphone: _microphone,
      ),
      key: key,
    );
  }

  Future<void> _stop() async {
    if (_example != null) return setState(() => _example = null);
    await _controller.stop();
    if (mounted) _refreshTargets();
  }

  Future<void> _retry() async {
    await _controller.stop();
    if (mounted) await _start();
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _controller, builder: (_, _) => _page());

  Widget _page() {
    final phase = _example ?? _controller.phase;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DesktopPageHeader(
          title: '방송 모드',
          subtitle: '선택한 화면에 번역 자막을 넣어 유튜브·치지직으로 방송해요.',
          actions: [
            if (phase != null)
              Semantics(liveRegion: true, child: _phaseBadge(phase)),
          ],
        ),
        const SizedBox(height: 12),
        if (_example != null) ...[
          const _Notice('예시 화면이에요. 실제 방송은 시작되지 않았어요.'),
          const SizedBox(height: 12),
        ] else if (phase == null) ...[
          _Notice(
            _monitor
                ? '방송을 시작하면 이 모니터에 보이는 알림·메신저와 PC에서 나는 모든 소리가 시청자에게 전달돼요. 알비노 창은 빼고 보내요.'
                : '방송을 시작하면 선택한 창과 PC에서 나는 모든 소리가 시청자에게 전달돼요.',
          ),
          const SizedBox(height: 12),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final side = phase == null ? _settingsCard() : _statusCard(phase);
            if (width < 820) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _screenCard(width, phase),
                  const SizedBox(height: 16),
                  side,
                ],
              );
            }
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _screenCard(width - 358, phase)),
                  const SizedBox(width: 18),
                  SizedBox(width: 340, child: side),
                ],
              ),
            );
          },
        ),
        if (widget.showStateExamples && _controller.phase == null) ...[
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
            selected: _example == null ? 0 : _example!.index + 1,
            onSelected: (index) => setState(
              () => _example = index == 0
                  ? null
                  : BroadcastPhase.values[index - 1],
            ),
          ),
        ],
      ],
    );
  }

  Widget _screenCard(double width, BroadcastPhase? phase) {
    final size = Size(width - 2, (width - 2) * 9 / 16);
    final preview = _controller.preview;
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
                  child: _CardTitle(phase == null ? '방송할 화면' : '방송 화면 미리보기'),
                ),
                if (_example != null) const DesktopBadge('예시 화면'),
              ],
            ),
          ),
          if (phase == null) _sourcePicker(),
          if (_example != null)
            TranslationPreview(size: size, showOriginal: !_captions)
          else if (preview != null)
            Semantics(
              label: '시청자에게 보이는 화면',
              image: true,
              child: Image.memory(
                preview,
                width: size.width,
                height: size.height,
                fit: BoxFit.contain,
                gaplessPlayback: true,
                excludeFromSemantics: true,
              ),
            )
          else
            Container(
              height: size.height - 16,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: DesktopColors.background,
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.all(16),
              child: Text(
                phase == null
                    ? '방송을 시작하면 시청자에게 보이는 화면이 여기에 표시돼요.'
                    : phase.isFailure
                    ? '지금은 방송하고 있지 않아요.'
                    : '화면을 불러오고 있어요.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  color: DesktopColors.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sourcePicker() {
    final targets = _targets
        .where((target) => target.kind.isMonitor == _monitor)
        .toList();
    return Padding(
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
          _label(_monitor ? '방송할 모니터' : '방송할 창'),
          Row(
            children: [
              Expanded(
                child: _dropdown<int>(
                  key: const ValueKey('broadcast-source'),
                  value: _source?.handle,
                  hint: _loadingTargets
                      ? '목록을 불러오고 있어요'
                      : _targetsFailed
                      ? '목록을 불러오지 못했어요. 새로고침을 눌러 주세요'
                      : targets.isEmpty
                      ? '열려 있는 화면이 없어요'
                      : '선택하세요',
                  items: {
                    for (final target in targets)
                      target.handle: _nameOf(target),
                  },
                  onChanged: (handle) =>
                      setState(() => _source = _find(handle)),
                ),
              ),
              const SizedBox(width: 8),
              DesktopSecondaryButton(
                label: '새로고침',
                padding: 14,
                onPressed: _loadingTargets ? null : _refreshTargets,
              ),
            ],
          ),
        ],
      ),
    );
  }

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
          hint: '스튜디오에 나온 키를 붙여 넣으세요',
          secret: true,
        ),
        const SizedBox(height: 4),
        const Text(
          '저장하지 않아요. 이 화면을 나가면 지워져요.',
          style: TextStyle(fontSize: 12, color: DesktopColors.textSecondary),
        ),
        const SizedBox(height: 10),
        _label('화질'),
        _dropdown<BroadcastQuality>(
          key: const ValueKey('broadcast-quality'),
          value: _quality,
          hint: '화질을 선택하세요',
          items: {
            for (final quality in BroadcastQuality.values)
              quality: quality.label,
          },
          onChanged: (value) => setState(() => _quality = value ?? _quality),
        ),
        const SizedBox(height: 12),
        _toggle('번역 자막 넣기', _captions, (value) => _captions = value),
        const SizedBox(height: 10),
        _toggle('마이크 켜기', _microphone, (value) => _microphone = value),
        const SizedBox(height: 10),
        const Text(
          '자막은 개인 번역 모드에서 화면을 번역하는 동안 방송에 들어가요.',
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
        _primary('방송 시작', _start),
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

  Widget _dropdown<T>({
    required Key key,
    required T? value,
    required String hint,
    required Map<T, String> items,
    required ValueChanged<T?> onChanged,
  }) => Container(
    height: 36,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: BoxDecoration(
      border: Border.all(color: DesktopColors.borderStrong),
      borderRadius: BorderRadius.circular(8),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        key: key,
        value: items.containsKey(value) ? value : null,
        isExpanded: true,
        isDense: true,
        menuMaxHeight: 360,
        style: const TextStyle(
          fontFamily: 'Noto Sans KR',
          fontSize: 13,
          color: DesktopColors.text,
        ),
        hint: Text(
          hint,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13,
            color: DesktopColors.textSecondary,
          ),
        ),
        disabledHint: Text(
          hint,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13,
            color: DesktopColors.textSecondary,
          ),
        ),
        items: [
          for (final MapEntry(key: value, value: label) in items.entries)
            DropdownMenuItem(
              value: value,
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: onChanged,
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

  Widget _statusCard(BroadcastPhase phase) {
    final example = _example != null;
    final settings = example ? null : _controller.settings;
    final stats = _controller.stats;
    final measured = !example && phase == BroadcastPhase.live;
    final active = !example && _controller.isActive;
    return DesktopCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CardTitle(example ? '방송 상태 · 예시' : '방송 상태'),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: phase.isFailure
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
                ('화면', settings == null ? '예시' : _nameOf(settings.target)),
                ('플랫폼', (settings?.platform ?? _platform).label),
                ('화질', (settings?.quality ?? _quality).label),
                ('번역 자막', _captionState(settings?.captions ?? _captions)),
                (
                  '마이크',
                  _deviceState(
                    settings?.microphone ?? _microphone,
                    active && !stats.microphone,
                  ),
                ),
                ('PC 소리', _deviceState(true, active && !stats.sound)),
              ])
                _row(label, value),
              if (active && stats.minimized) ...[
                const SizedBox(height: 6),
                const _Notice('방송하는 창이 최소화되어 시청자에게 마지막 화면이 보여요. 창을 다시 열어 주세요.'),
              ],
              const Divider(height: 20, color: DesktopColors.border),
              for (final (label, value) in [
                ('비트레이트', '${stats.bitrateKbps.round()} kbps'),
                ('fps', stats.fps.toStringAsFixed(1)),
                ('놓친 화면', '${stats.droppedFrames}장'),
                ('재연결', '${stats.reconnects}번'),
              ])
                _row(label, measured ? value : '—'),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: _actions(phase),
          ),
        ],
      ),
    );
  }

  String _captionState(bool on) => !on
      ? '꺼짐'
      : _example != null || _controller.showsCaptions
      ? '켜짐'
      : '켜짐 · 번역 중인 화면 없음';

  static String _deviceState(bool on, bool missing) => !on
      ? '꺼짐'
      : missing
      ? '장치를 찾는 중'
      : '켜짐';

  Widget _actions(BroadcastPhase phase) {
    Widget back(String label) => DesktopSecondaryButton(
      key: const ValueKey('broadcast-stop'),
      label: label,
      borderColor: phase.isFailure
          ? DesktopColors.borderStrong
          : DesktopColors.danger,
      onPressed: _stop,
    );
    if (phase == BroadcastPhase.connecting) return back('연결 취소');
    if (!phase.isFailure) return back('방송 중지');
    // The key is gone after the page was left.
    if (!phase.canRetry || _example != null || _key.text.trim().isEmpty) {
      return back('방송 설정으로 돌아가기');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _primary('다시 시작', _retry),
        const SizedBox(height: 8),
        back('방송 설정으로 돌아가기'),
      ],
    );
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
    final label = _example == null ? phase.label : '${phase.label} · 예시';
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

extension on CaptureTargetKind {
  bool get isMonitor => this == CaptureTargetKind.monitor;
}
