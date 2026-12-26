import 'package:albino_client/core/errors/app_exception.dart';
import 'package:albino_client/core/platform/platform_text.dart';
import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_gradients.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/features/capture/data/capture_session.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/translator/overlay_examples.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

enum _ListState { items, empty, loading }

/// Window and monitor picker (WD-B). Returns the chosen [CaptureTarget].
class TargetDialog extends StatefulWidget {
  const TargetDialog({
    this.initialTarget,
    this.loadTargets,
    this.showStates = false,
    super.key,
  });

  final CaptureTarget? initialTarget;

  /// Lists the open windows and monitors. When null, example windows are shown.
  final Future<List<CaptureTarget>> Function()? loadTargets;

  /// Development-only tabs for the empty and loading frames.
  final bool showStates;

  @override
  State<TargetDialog> createState() => _TargetDialogState();
}

class _TargetDialogState extends State<TargetDialog> {
  static const _examples = [
    ('게임 창 · 예시', '게임 · 1920 × 1080 · 창 모드', '게임 미리보기'),
    ('동영상 창 · 예시', '영상 · 1280 × 720', '영상 미리보기'),
    ('문서 창 · 예시', '일반 프로그램 · 960 × 640', '텍스트 미리보기'),
  ];

  static CaptureTarget _example(int index) => CaptureTarget(
    kind: CaptureTargetKind.window,
    handle: -1 - index,
    title: _examples[index].$1,
    bounds: const ScreenRect(x: 0, y: 0, width: 1920, height: 1080),
    dpi: 96,
    isPrimary: false,
  );

  late CaptureTarget? _selected = widget.initialTarget;
  late _ListState _state = _isExample ? _ListState.items : _ListState.loading;
  List<CaptureTarget> _targets = const [];
  bool _failed = false;

  /// Whether macOS does not allow this app to record the screen.
  bool _denied = false;
  String _query = '';

  bool get _isExample => widget.loadTargets == null;

  @override
  void initState() {
    super.initState();
    if (_isExample) {
      _targets = [for (var i = 0; i < _examples.length; i++) _example(i)];
    } else {
      _load();
    }
  }

  void _show(_ListState state) => setState(() {
    _state = state;
    _query = '';
    if (state != _ListState.items) _selected = null;
  });

  void _refresh() {
    if (_isExample) return _show(_ListState.items);
    setState(() {
      _state = _ListState.loading;
      _query = '';
    });
    _load();
  }

  Future<void> _load() async {
    var targets = const <CaptureTarget>[];
    var failed = false;
    var denied = false;
    try {
      targets = _named(await widget.loadTargets!());
    } on AppException catch (error) {
      failed = true;
      denied = error.code == CaptureErrorCode.accessDenied;
    }
    if (!mounted) return;
    setState(() {
      _targets = targets;
      _failed = failed;
      _denied = denied;
      _state = targets.isEmpty ? _ListState.empty : _ListState.items;
      // A window that closed meanwhile must not stay selected.
      _selected = targets
          .where((target) => target.handle == _selected?.handle)
          .firstOrNull;
    });
  }

  /// Windows names a monitor by its device, which says nothing to users.
  static List<CaptureTarget> _named(List<CaptureTarget> targets) {
    final monitors = targets.where(_isMonitor).toList();
    return [
      ...targets.where((target) => !_isMonitor(target)),
      for (final (index, monitor) in monitors.indexed)
        CaptureTarget(
          kind: monitor.kind,
          handle: monitor.handle,
          title: '모니터 ${index + 1}${monitor.isPrimary ? ' · 주 모니터' : ''}',
          bounds: monitor.bounds,
          dpi: monitor.dpi,
          isPrimary: monitor.isPrimary,
        ),
    ];
  }

  static bool _isMonitor(CaptureTarget target) =>
      target.kind == CaptureTargetKind.monitor;

  @override
  Widget build(BuildContext context) => WindowsTheme(
    child: Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showStates) ...[
              ExampleTabs(
                labels: const ['예시 목록', '목록 없음', '불러오는 중'],
                selected: _state.index,
                onSelected: (index) => _show(_ListState.values[index]),
              ),
              const SizedBox(height: 10),
            ],
            Flexible(child: SizedBox(height: 612, child: _card())),
          ],
        ),
      ),
    ),
  );

  Widget _card() => WindowsFrame(
    fill: true,
    header: Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 14),
      child: _header(),
    ),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_state == _ListState.loading)
            ..._loading()
          else ...[
            const Text(
              '실행 중인 창',
              style: TextStyle(fontSize: 12, color: WindowsColors.muted),
            ),
            const SizedBox(height: 5),
            _search(),
            const SizedBox(height: 20),
            ..._list(),
          ],
        ],
      ),
    ),
    footer: Padding(
      padding: const EdgeInsets.fromLTRB(24, 11, 24, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          WindowsButton(
            '취소',
            width: 94,
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 10),
          WindowsButton(
            '번역 시작',
            key: const ValueKey('target-start'),
            width: 112,
            kind: WindowsButtonKind.primary,
            onPressed: _selected == null
                ? null
                : () => Navigator.pop(context, _selected),
          ),
        ],
      ),
    ),
  );

  Widget _header() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isExample ? '번역할 창 선택' : '번역할 화면 선택',
              style: const TextStyle(fontSize: 22),
            ),
            const SizedBox(height: 4),
            Text(
              !_isExample
                  ? '번역할 창이나 모니터를 선택하세요.'
                  : _state == _ListState.loading
                  ? '열려 있는 창을 확인하는 화면 예시입니다.'
                  : '화면 확인용 예시 목록입니다. 실제 실행 중인 창이 아닙니다.',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textInverseMuted,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(width: 12),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: WindowsButton(
          '새로고침',
          width: MediaQuery.sizeOf(context).width < 500 ? 80 : 120,
          onPressed: _state == _ListState.loading ? null : _refresh,
        ),
      ),
    ],
  );

  Widget _search() {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.medium),
      borderSide: BorderSide(color: color),
    );
    return TextField(
      key: ValueKey(_state),
      style: const TextStyle(fontSize: 13, color: WindowsColors.text),
      decoration: InputDecoration(
        hintText: _isExample ? '창 이름 검색' : '창이나 모니터 이름 검색',
        hintStyle: const TextStyle(fontSize: 13, color: WindowsColors.muted),
        isDense: true,
        constraints: const BoxConstraints(maxHeight: 35),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        enabledBorder: border(WindowsColors.fieldBorder),
        focusedBorder: border(WindowsColors.accent),
      ),
      onChanged: (value) => setState(() {
        _query = value;
        // A window hidden by the search must not stay silently selected.
        if (!(_selected?.title.contains(value) ?? true)) _selected = null;
      }),
    );
  }

  List<Widget> _list() {
    final targets = _state == _ListState.empty
        ? const <CaptureTarget>[]
        : _targets.where((target) => target.title.contains(_query)).toList();
    if (targets.isEmpty) return [_empty()];
    final monitors = targets.where(_isMonitor);
    return [
      for (final target in targets)
        if (!_isMonitor(target)) _tile(target),
      if (monitors.isNotEmpty) ...[
        const Text(
          '모니터 전체',
          style: TextStyle(fontSize: 12, color: WindowsColors.muted),
        ),
        const SizedBox(height: 8),
        for (final target in monitors) _tile(target),
      ],
      const SizedBox(height: 14),
      Container(
        constraints: const BoxConstraints(minHeight: 48),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: WindowsColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
        child: Text(
          _selected != null && _isMonitor(_selected!)
              ? '이 모니터에 보이는 알림, 메신저 등 모든 화면이 번역 서버로 전송돼요. '
                    '알비노 창은 제외돼요.'
              : '선택한 창의 화면만 처리합니다. 보호된 창은 선택할 수 없어요.',
          style: const TextStyle(fontSize: 12, color: WindowsColors.muted),
        ),
      ),
    ];
  }

  Widget _tile(CaptureTarget target) {
    final selected = _selected?.handle == target.handle;
    final (name, detail, thumbnail) = _isExample
        ? _examples[-1 - target.handle]
        : (
            target.title,
            '${target.bounds.width} × ${target.bounds.height}',
            _isMonitor(target) ? '모니터 전체' : '실행 중인 창',
          );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? WindowsColors.accentSoft : Colors.white,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.medium),
            side: BorderSide(
              color: selected ? WindowsColors.accent : WindowsColors.border,
            ),
          ),
          child: InkWell(
            onTap: () => setState(() => _selected = target),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    width: 104,
                    height: 64,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      gradient: AppGradients.preview,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                    ),
                    child: Text(
                      thumbnail,
                      style: const TextStyle(fontSize: 10, color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: SizedBox(
                      height: 64,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            detail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: WindowsColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (selected) const WindowsBadge('선택됨'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _empty() => Container(
    constraints: const BoxConstraints(minHeight: 294),
    alignment: Alignment.center,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: WindowsColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.medium),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _denied
              ? '화면 녹화를 허용해 주세요'
              : _failed
              ? '창 목록을 불러오지 못했어요'
              : '선택할 수 있는 창이 없어요',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 20),
        ),
        const SizedBox(height: 8),
        Text(
          _denied
              ? PlatformText.macCapturePermission
              : '번역할 프로그램을 실행하고 최소화를 해제한 뒤 다시 확인하세요.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: WindowsColors.muted),
        ),
        const SizedBox(height: 22),
        WindowsButton('목록 새로고침', width: 140, onPressed: _refresh),
      ],
    ),
  );

  List<Widget> _loading() {
    Widget bar(double factor) => FractionallySizedBox(
      widthFactor: factor,
      child: Container(
        height: 13,
        decoration: BoxDecoration(
          color: WindowsColors.border,
          borderRadius: BorderRadius.circular(7),
        ),
      ),
    );
    return [
      for (var i = 0; i < 3; i++)
        Container(
          height: 96,
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: WindowsColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.medium),
          ),
          child: Row(
            children: [
              Container(
                width: 104,
                decoration: BoxDecoration(
                  color: WindowsColors.border,
                  borderRadius: BorderRadius.circular(AppRadius.small),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [bar(.55), const SizedBox(height: 11), bar(.41)],
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 18),
      Text(
        _isExample ? '잠시 후 창 목록이 표시됩니다. · 예시' : '잠시 후 창 목록이 표시됩니다.',
        style: const TextStyle(fontSize: 13, color: WindowsColors.muted),
      ),
    ];
  }
}
