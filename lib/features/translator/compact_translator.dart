import 'package:albino_client/features/overlay/control_shortcuts.dart';
import 'package:albino_client/features/overlay/floating_controls.dart';
import 'package:albino_client/features/overlay/overlay_poc_screen.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/translator/compact_popup.dart';
import 'package:albino_client/features/translator/desktop_workspace.dart';
import 'package:albino_client/features/translator/translation_preview.dart';
import 'package:flutter/material.dart';

/// Compact desktop workspace based on the popup design.
class CompactTranslator extends StatefulWidget {
  const CompactTranslator({required this.isDevelopment, super.key});

  final bool isDevelopment;

  @override
  State<CompactTranslator> createState() => _CompactTranslatorState();
}

class _CompactTranslatorState extends State<CompactTranslator> {
  final _session = TranslationSession();
  late final _floating = FloatingControls(_session);
  ControlShortcuts? _controls;
  String _source = '자동 감지 · 영어';
  String _mode = '화면 글자';
  Rect? _region;
  bool _personal = false;

  bool get _active =>
      _session.state == TranslationState.running ||
      _session.state == TranslationState.paused;

  @override
  void initState() {
    super.initState();
    _controls = ControlShortcuts(onCommand: _handleCommand);
    _session.addListener(_sessionChanged);
  }

  void _sessionChanged() {
    if (!_active && !_session.busy) _floating.setVisible(false);
  }

  Future<void> _handleCommand(String command) async {
    if (command == 'windowClosed') {
      _floating.windowClosed();
    } else if (command != 'start') {
      await _session.handleCommand(command);
    }
  }

  @override
  void dispose() {
    _controls?.dispose();
    _session.removeListener(_sessionChanged);
    _floating.dispose();
    _session.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    await _session.start();
    if (mounted && _active) await _floating.setVisible(true);
  }

  void _resetForm() => setState(() {
    _source = '자동 감지 · 영어';
    _mode = '화면 글자';
    _region = null;
  });

  void _changeRegion(bool enabled) {
    if (enabled) {
      _selectRegion();
    } else {
      setState(() => _region = null);
    }
  }

  Future<void> _selectRegion() async {
    final region = await showDialog<Rect>(
      context: context,
      builder: (context) => RegionPreviewDialog(initialRegion: _region),
    );
    if (mounted && region != null) setState(() => _region = region);
  }

  Future<void> _settings() async {
    final action = await showDialog<_SettingsAction>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('설정'),
        content: const Text(
          '언어와 번역 대상은 현재 UI 미리보기 설정입니다. 실제 인식·번역 연결 시 적용됩니다.',
        ),
        actions: [
          if (widget.isDevelopment && !_active && !_session.busy)
            TextButton(
              onPressed: () =>
                  Navigator.pop(context, _SettingsAction.diagnostics),
              child: const Text('개발 진단'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context, _SettingsAction.reset),
            child: const Text('기본값 복원'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('확인'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == _SettingsAction.diagnostics) {
      await _openDiagnostics();
    } else if (action == _SettingsAction.reset) {
      setState(() {
        _source = '자동 감지 · 영어';
        _mode = '화면 글자';
        _region = null;
      });
    }
  }

  Future<void> _openDiagnostics() async {
    // The diagnostics route owns the channel's single event handler.
    _controls?.dispose();
    _controls = null;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (context) => const OverlayPocScreen()),
    );
    if (mounted) {
      _controls = ControlShortcuts(onCommand: _handleCommand);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth >= 850) {
        return ListenableBuilder(
          listenable: Listenable.merge([_session, _floating]),
          builder: (context, _) => DesktopWorkspace(
            personal: _personal,
            session: _session,
            region: _region,
            showHome: () => setState(() => _personal = false),
            showPersonal: () => setState(() => _personal = true),
            onSettings: _settings,
            onSelectRegion: _selectRegion,
            onStart: _start,
            onShowControls: _active ? () => _floating.setVisible(true) : null,
            controlsError: _floating.errorCode,
            errorNotice: _session.state == TranslationState.error
                ? _errorNotice()
                : null,
          ),
        );
      }
      return _compact();
    },
  );

  Widget _compact() => ListenableBuilder(
    listenable: _session,
    builder: (context, _) => CompactPopup(
      state: _session.state,
      busy: _session.busy,
      original: _session.original,
      onPause: _session.pause,
      onResume: _session.resume,
      onStop: _session.stop,
      onOriginal: _session.toggleOriginal,
      source: _source,
      mode: _mode,
      hasRegion: _region != null,
      onSourceChanged: (value) => setState(() => _source = value),
      onModeChanged: (value) => setState(() => _mode = value),
      onRegionChanged: _changeRegion,
      onSettings: _settings,
      onStart: _start,
      onCancel: _resetForm,
      errorNotice: _session.state == TranslationState.error
          ? _errorNotice()
          : null,
    ),
  );
  Widget _errorNotice() {
    final code = _session.errorCode;
    return switch (code) {
      'access_denied' || 'capture_access_denied' => const _Notice(
        title: '화면 접근 권한이 필요해요',
        detail: 'Windows의 화면 접근 설정을 확인하고 다시 시도하세요.',
      ),
      'invalid_target' || 'unsupported_target' => const _Notice(
        title: '이 창은 현재 사용할 수 없어요',
        detail: '지원되는 외부 창을 연결한 뒤 다시 시도하세요.',
      ),
      _ => _Notice(
        title: '오버레이를 연결하지 못했어요',
        detail: 'Windows 연결 상태를 확인한 뒤 다시 시도하세요. 오류 코드 ${code ?? '알 수 없음'}',
      ),
    };
  }
}

enum _SettingsAction { reset, diagnostics }

class _Notice extends StatelessWidget {
  const _Notice({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xfffff1dc),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(detail, style: const TextStyle(fontSize: 12, height: 1.4)),
      ],
    ),
  );
}
