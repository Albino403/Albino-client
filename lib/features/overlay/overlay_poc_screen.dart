import 'package:albino_client/features/overlay/control_shortcuts.dart';
import 'package:albino_client/features/overlay/floating_controls.dart';
import 'package:albino_client/features/overlay/overlay_controller.dart';
import 'package:albino_client/features/overlay/translation_controls.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:flutter/material.dart';

class OverlayPocScreen extends StatefulWidget {
  const OverlayPocScreen({super.key});

  @override
  State<OverlayPocScreen> createState() => _OverlayPocScreenState();
}

class _OverlayPocScreenState extends State<OverlayPocScreen> {
  late final _controller = OverlayController(onTargetClosed: _session.stop);
  final _hwnd = TextEditingController();
  final _session = TranslationSession();
  late final _floating = FloatingControls(_session);
  late final _shortcuts = ControlShortcuts(onCommand: _handleCommand);

  Future<void> _handleCommand(String command) async {
    if (command == 'windowClosed') {
      _floating.windowClosed();
    } else {
      await _session.handleCommand(command);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _hwnd.dispose();
    _shortcuts.dispose();
    _floating.dispose();
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Albino')),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, child) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('투명 오버레이 PoC'),
            Text(_controller.status),
            SizedBox(
              width: 280,
              child: TextField(
                controller: _hwnd,
                decoration: const InputDecoration(
                  labelText: 'HWND (10진수 또는 0x16진수)',
                ),
              ),
            ),
            TextButton(
              onPressed: _controller.busy
                  ? null
                  : () => _controller.attach(_hwnd.text),
              child: const Text('HWND 연결'),
            ),
            for (final action in <String, Future<void> Function()>{
              '전면 창 지정 (3초 후)': _controller.attachForeground,
              '추적 시작': _controller.start,
              '추적 종료': _controller.stop,
              '대상 연결 해제': _controller.detach,
              '오버레이 생성': _controller.create,
              '오버레이 표시': _controller.show,
              '오버레이 숨김': _controller.hide,
              '오버레이 종료': _controller.close,
              'Mock 프레임 전송': _controller.sendMockFrame,
              '프레임 초기화': _controller.clearFrame,
            }.entries)
              TextButton(
                onPressed: _controller.busy ? null : action.value,
                child: Text(action.key),
              ),
            if (_controller.snapshot case final snapshot?)
              Text(
                '상태 ${snapshot.state} / 추적 ${snapshot.tracking} / '
                '표시 ${snapshot.visible}\n'
                '좌표 (${snapshot.x}, ${snapshot.y}) px\n'
                '크기 ${snapshot.width} × ${snapshot.height} px / '
                'DPI ${snapshot.dpi}',
              ),
            const Divider(),
            TranslationControls(session: _session),
            ListenableBuilder(
              listenable: _floating,
              builder: (context, _) => Column(
                children: [
                  TextButton(
                    onPressed: () => _floating.setVisible(!_floating.visible),
                    child: Text(_floating.visible ? '플로팅 제어 숨김' : '플로팅 제어 표시'),
                  ),
                  if (_floating.errorCode case final code?)
                    Text('제어 창 오류 $code'),
                ],
              ),
            ),
            ListenableBuilder(
              listenable: _shortcuts,
              builder: (context, _) => Column(
                children: [
                  TextButton(
                    onPressed: () => _shortcuts.setEnabled(!_shortcuts.enabled),
                    child: Text(_shortcuts.enabled ? '전역 단축키 해제' : '전역 단축키 등록'),
                  ),
                  const Text('Ctrl+Alt+P 일시정지 / O 원본 / H 표시 / Q 종료'),
                  if (_shortcuts.errorCode case final code?)
                    Text('단축키 오류 $code'),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
