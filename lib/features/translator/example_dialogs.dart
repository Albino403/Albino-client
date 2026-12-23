import 'package:albino_client/features/translator/overlay_examples.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

enum _ListState { items, empty, loading }

/// Example window picker (WD-B). It never enumerates real windows.
class ExampleTargetDialog extends StatefulWidget {
  const ExampleTargetDialog({this.initialTarget, super.key});

  final String? initialTarget;

  @override
  State<ExampleTargetDialog> createState() => _ExampleTargetDialogState();
}

class _ExampleTargetDialogState extends State<ExampleTargetDialog> {
  static const _windows = [
    ('게임 창 · 예시', '게임 · 1920 × 1080 · 창 모드', '게임 미리보기'),
    ('동영상 창 · 예시', '영상 · 1280 × 720', '영상 미리보기'),
    ('문서 창 · 예시', '일반 프로그램 · 960 × 640', '텍스트 미리보기'),
  ];

  late String? _selected = widget.initialTarget;
  _ListState _state = _ListState.items;
  String _query = '';

  void _show(_ListState state) => setState(() {
    _state = state;
    _query = '';
    if (state != _ListState.items) _selected = null;
  });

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
            ExampleTabs(
              labels: const ['예시 목록', '목록 없음', '불러오는 중'],
              selected: _state.index,
              onSelected: (index) => _show(_ListState.values[index]),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: SizedBox(height: 612, child: WindowsCard(child: _card())),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _card() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(),
              const SizedBox(height: 20),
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
      ),
      const Divider(height: 1, color: WindowsColors.border),
      Padding(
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
    ],
  );

  Widget _header() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '번역할 창 선택',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              _state == _ListState.loading
                  ? '열려 있는 창을 확인하는 화면 예시입니다.'
                  : '화면 확인용 예시 목록입니다. 실제 실행 중인 창이 아닙니다.',
              style: const TextStyle(fontSize: 13, color: WindowsColors.muted),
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
          onPressed: _state == _ListState.loading
              ? null
              : () => _show(_ListState.items),
        ),
      ),
    ],
  );

  Widget _search() {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: color),
    );
    return TextField(
      key: ValueKey(_state),
      style: const TextStyle(fontSize: 13, color: WindowsColors.text),
      decoration: InputDecoration(
        hintText: '창 이름 검색',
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
        if (!(_selected?.contains(value) ?? true)) _selected = null;
      }),
    );
  }

  List<Widget> _list() {
    final windows = _state == _ListState.empty
        ? const <(String, String, String)>[]
        : _windows.where((window) => window.$1.contains(_query)).toList();
    if (windows.isEmpty) return [_empty()];
    return [
      for (final (name, detail, thumbnail) in windows)
        _window(name, detail, thumbnail),
      const SizedBox(height: 14),
      Container(
        constraints: const BoxConstraints(minHeight: 48),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: WindowsColors.surface,
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Text(
          '선택한 창의 화면만 처리합니다. 보호된 창은 선택할 수 없어요.',
          style: TextStyle(fontSize: 12, color: WindowsColors.muted),
        ),
      ),
    ];
  }

  Widget _window(String name, String detail, String thumbnail) {
    final selected = _selected == name;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? WindowsColors.accentSoft : Colors.white,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color: selected ? WindowsColors.accent : WindowsColors.border,
            ),
          ),
          child: InkWell(
            onTap: () => setState(() => _selected = name),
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
                      color: WindowsColors.thumbnail,
                      borderRadius: BorderRadius.circular(6),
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
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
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
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          '선택할 수 있는 창이 없어요',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        const Text(
          '번역할 프로그램을 실행하고 최소화를 해제한 뒤 다시 확인하세요.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: WindowsColors.muted),
        ),
        const SizedBox(height: 22),
        WindowsButton(
          '목록 새로고침',
          width: 140,
          onPressed: () => _show(_ListState.items),
        ),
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
          borderRadius: BorderRadius.circular(5),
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
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Container(
                width: 104,
                decoration: BoxDecoration(
                  color: WindowsColors.border,
                  borderRadius: BorderRadius.circular(6),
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
      const Text(
        '잠시 후 창 목록이 표시됩니다. · 예시',
        style: TextStyle(fontSize: 13, color: WindowsColors.muted),
      ),
    ];
  }
}

enum StatusExampleAction { chooseTarget, chooseRegion }

enum _Tone { warning, error, progress }

typedef _StatusExample = ({
  String badge,
  _Tone tone,
  String title,
  String first,
  String second,
  String action,
});

/// Error and notice cards (WD-G). None of them reflects a real failure.
class StatusExamplesDialog extends StatefulWidget {
  const StatusExamplesDialog({super.key});

  @override
  State<StatusExamplesDialog> createState() => _StatusExamplesDialogState();
}

class _StatusExamplesDialogState extends State<StatusExamplesDialog> {
  static const _noText = 3;
  static const _failed = 4;
  static const _retrying = 5;

  static const List<_StatusExample> _examples = [
    (
      badge: '창 종료',
      tone: _Tone.warning,
      title: '대상 창이 종료됐어요',
      first: '번역하던 프로그램 창을 더 이상 찾을 수 없어요.',
      second: '다른 창을 선택하면 번역을 다시 시작할 수 있어요.',
      action: '대상 다시 선택',
    ),
    (
      badge: '접근 거부',
      tone: _Tone.warning,
      title: '화면 캡처가 허용되지 않았어요',
      first: '선택한 창의 화면에 접근하지 못했어요.',
      second: '창 선택 창을 다시 열어 대상을 선택해 주세요.',
      action: '창 선택 다시 열기',
    ),
    (
      badge: '지원 제한',
      tone: _Tone.warning,
      title: '이 창은 현재 지원하지 않아요',
      first: '보호된 영상이나 일부 전체 화면은 처리할 수 없어요.',
      second: '지원되는 일반 창이나 창 모드를 선택해 주세요.',
      action: '다른 창 선택',
    ),
    (
      badge: '문자 인식 없음',
      tone: _Tone.warning,
      title: '읽을 수 있는 글자가 없어요',
      first: '화면에서 영어 문자를 찾지 못했어요.',
      second: '대상 화면과 번역 영역을 확인한 뒤 다시 시도하세요.',
      action: '영역 다시 지정',
    ),
    (
      badge: '연결 실패',
      tone: _Tone.error,
      title: '번역 서버에 연결하지 못했어요',
      first: '번역 결과를 받아오지 못했어요.',
      second: '인터넷 연결을 확인하고 다시 시도해 주세요.',
      action: '다시 시도',
    ),
    (
      badge: '재시도',
      tone: _Tone.progress,
      title: '번역을 다시 요청하고 있어요',
      first: '선택한 창은 그대로 유지됩니다.',
      second: '요청이 끝나면 번역 결과를 다시 표시해요.',
      action: '재시도 중',
    ),
    (
      badge: '표시 대기',
      tone: _Tone.warning,
      title: '대상 창이 최소화됐어요',
      first: '번역 레이어를 잠시 숨겼어요.',
      second: '대상 창을 복원하면 표시를 다시 이어갑니다.',
      action: '대상 다시 선택',
    ),
  ];

  int _index = 0;

  VoidCallback? get _action => switch (_index) {
    _retrying => null,
    _failed => () => setState(() => _index = _retrying),
    _noText => () => Navigator.pop(context, StatusExampleAction.chooseRegion),
    _ => () => Navigator.pop(context, StatusExampleAction.chooseTarget),
  };

  @override
  Widget build(BuildContext context) {
    final example = _examples[_index];
    return WindowsTheme(
      child: Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ExampleTabs(
                  labels: [for (final example in _examples) example.badge],
                  selected: _index,
                  onSelected: (index) => setState(() => _index = index),
                ),
                const SizedBox(height: 10),
                WindowsCard(child: _card(example)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(_StatusExample example) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        height: 52,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: const Text(
          '알비노',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      const Divider(height: 1, color: WindowsColors.border),
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 167),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 17, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              switch (example.tone) {
                _Tone.warning => WindowsBadge.warning('${example.badge} · 예시'),
                _Tone.error => WindowsBadge(
                  '${example.badge} · 예시',
                  color: WindowsColors.danger,
                ),
                _Tone.progress => WindowsBadge('${example.badge} · 예시'),
              },
              const SizedBox(height: 10),
              Text(
                example.title,
                style: const TextStyle(
                  fontSize: 18,
                  height: 1.45,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              for (final line in [example.first, example.second])
                Text(
                  line,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 25 / 11,
                    color: WindowsColors.muted,
                  ),
                ),
            ],
          ),
        ),
      ),
      const Divider(height: 1, color: WindowsColors.border),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 15, 20, 18),
        child: Row(
          children: [
            WindowsButton(
              '닫기',
              width: 86,
              onPressed: () => Navigator.pop(context),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: WindowsButton(
                example.action,
                key: const ValueKey('status-action'),
                kind: WindowsButtonKind.primary,
                onPressed: _action,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
