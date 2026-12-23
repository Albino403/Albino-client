import 'package:albino_client/features/overlay/control_shortcuts.dart';
import 'package:albino_client/features/overlay/floating_controls.dart';
import 'package:albino_client/features/overlay/overlay_poc_screen.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/translator/compact_popup.dart';
import 'package:albino_client/features/translator/desktop_flow_preview.dart';
import 'package:albino_client/features/translator/desktop_workspace.dart';
import 'package:albino_client/features/translator/example_dialogs.dart';
import 'package:albino_client/features/translator/status_card.dart';
import 'package:albino_client/features/translator/translation_preview.dart';
import 'package:albino_client/features/translator/translation_settings.dart';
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
  TranslationSettings _translationSettings = const TranslationSettings();
  String _mode = '화면 글자';
  Rect? _region;
  String? _target;
  bool _errorShown = false;
  DesktopSection _section = DesktopSection.home;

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
    if (_session.busy) return;
    final failed = _session.state == TranslationState.error;
    if (failed && !_errorShown) _showError();
    _errorShown = failed;
  }

  Future<void> _showError() async {
    final action = await showDialog<StatusAction>(
      context: context,
      builder: (_) =>
          StatusDialog(info: StatusInfos.forError(_session.errorCode)),
    );
    if (!mounted) return;
    switch (action) {
      case StatusAction.chooseTarget:
        await _chooseTarget();
      case StatusAction.chooseRegion:
        await _selectRegion();
      case StatusAction.retry:
        await _start();
      case StatusAction.none || null:
        break;
    }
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

  /// The dialog confirms with "번역 시작", so a choice also starts the session.
  Future<void> _chooseTarget() async {
    final target = await showDialog<String>(
      context: context,
      builder: (_) => ExampleTargetDialog(initialTarget: _target),
    );
    if (!mounted || target == null) return;
    setState(() {
      if (target != _target) _region = null;
      _target = target;
    });
    _floating.target = target;
    await _start();
  }

  Future<void> _start() async {
    if (_target == null) return _chooseTarget();
    // A retry that fails again must be reported again.
    _errorShown = false;
    // No target window is connected yet, so the test labels must not float
    // over the desktop. The in-app preview shows the example instead.
    await _session.start(showOverlay: false);
    if (mounted && _active) await _floating.setVisible(true);
  }

  void _resetForm() => setState(() {
    _source = '자동 감지 · 영어';
    _translationSettings = _translationSettings.copyWith(source: _source);
    _mode = '화면 글자';
    _region = null;
    _target = null;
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
    final action = await showDialog<Object>(
      context: context,
      builder: (context) => TranslationSettingsDialog(
        initial: _translationSettings.copyWith(source: _source),
        showDiagnostics: widget.isDevelopment && !_active && !_session.busy,
      ),
    );
    if (!mounted) return;
    if (action == settingsDiagnostics) {
      await _openDiagnostics();
    } else if (action is TranslationSettings) {
      setState(() {
        _translationSettings = action;
        _source = action.source;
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
            section: _section,
            onSectionChanged: (value) => setState(() => _section = value),
            session: _session,
            source: _source,
            target: _translationSettings.target,
            captureTarget: _target,
            region: _region,
            onSettings: _settings,
            onSelectRegion: _selectRegion,
            onChooseTarget: _chooseTarget,
            onStart: _start,
            onFlowPreview: () => Navigator.of(context).push<void>(
              MaterialPageRoute(builder: (_) => const DesktopFlowPreview()),
            ),
            showDevelopmentPreview: widget.isDevelopment,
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
      target: _target,
      onSourceChanged: (value) => setState(() {
        _source = value;
        _translationSettings = _translationSettings.copyWith(source: value);
      }),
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
