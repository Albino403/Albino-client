import 'dart:async';
import 'dart:io';

import 'package:albino_client/core/errors/app_exception.dart';
import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/features/capture/data/capture_session.dart';
import 'package:albino_client/features/capture/data/capture_target_source.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/capture/domain/captured_frame.dart';
import 'package:albino_client/features/capture/presentation/capture_consent_dialog.dart';
import 'package:albino_client/features/capture/presentation/region_picker.dart';
import 'package:albino_client/features/history/presentation/history_controller.dart';
import 'package:albino_client/features/history/presentation/history_screen.dart';
import 'package:albino_client/features/overlay/control_shortcuts.dart';
import 'package:albino_client/features/overlay/floating_controls.dart';
import 'package:albino_client/features/overlay/live_translation.dart';
import 'package:albino_client/features/overlay/overlay_poc_screen.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/settings/data/settings_store.dart';
import 'package:albino_client/features/settings/domain/app_settings.dart';
import 'package:albino_client/features/settings/domain/translation_mode.dart';
import 'package:albino_client/features/speech/speech_reader.dart';
import 'package:albino_client/features/translation/data/screen_translation_api.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:albino_client/features/translation/domain/translation_result.dart';
import 'package:albino_client/features/translation/presentation/translation_controller.dart';
import 'package:albino_client/features/translator/compact_popup.dart';
import 'package:albino_client/features/translator/desktop_flow_preview.dart';
import 'package:albino_client/features/translator/desktop_workspace.dart';
import 'package:albino_client/features/translator/status_card.dart';
import 'package:albino_client/features/translator/target_dialog.dart';
import 'package:albino_client/features/translator/translation_preview.dart';
import 'package:albino_client/features/translator/translation_settings.dart';
import 'package:flutter/material.dart';

/// Compact desktop workspace based on the popup design.
class CompactTranslator extends StatefulWidget {
  const CompactTranslator({
    required this.isDevelopment,
    this.apiBaseUrl,
    this.initialSettings = const AppSettings(),
    this.dataDirectory,
    this.translate,
    super.key,
  });

  final bool isDevelopment;
  final Uri? apiBaseUrl;
  final AppSettings initialSettings;

  /// Where settings and history are kept, or null to keep nothing.
  final Directory? dataDirectory;

  /// Replaces the translation server in tests.
  final TranslateFrame? translate;

  @override
  State<CompactTranslator> createState() => _CompactTranslatorState();
}

class _CompactTranslatorState extends State<CompactTranslator> {
  final _channel = NativeChannel();
  final _session = TranslationSession();
  late final _capture = CaptureSession(_channel);
  late final _api = widget.apiBaseUrl == null
      ? null
      : ScreenTranslationApi(baseUrl: widget.apiBaseUrl!);
  late final _translation = TranslationController(
    readFrame: _readFrame,
    translate: widget.translate ?? _api?.translate ?? _translateWithoutServer,
    deleteSession: _api?.deleteSession ?? (_) async {},
  );
  late final _live = LiveTranslation(
    session: _session,
    translation: _translation,
    capture: _capture,
  );
  late final _floating = FloatingControls(_session);
  ControlShortcuts? _controls;
  late final _settingsStore = SettingsStore(widget.dataDirectory);
  late final _history = HistoryController(widget.dataDirectory);
  late AppSettings _saved = widget.initialSettings;
  List<TranslatedItem>? _recordedItems;
  TranslationSettings _translationSettings = const TranslationSettings();
  String _mode = '화면 글자';
  ScreenRect? _region;

  /// The dragged part of the frame that [_region] was made from.
  Rect? _selection;
  CaptureTarget? _target;
  CapturedFrame? _lastFrame;
  CapturedFrame? _shownFrame;
  bool _hasConsent = false;
  bool _choosingRegion = false;
  bool _errorShown = false;
  bool _shortcutsWanted = false;
  DesktopSection _section = DesktopSection.home;

  String get _source =>
      _saved.source == SourceLanguage.english ? '영어' : '자동 감지 · 영어';

  bool get _active =>
      _session.state == TranslationState.running ||
      _session.state == TranslationState.paused;

  @override
  void initState() {
    super.initState();
    _controls = ControlShortcuts(onCommand: _handleCommand);
    _session.addListener(_sessionChanged);
    // Created here so that it follows the session from the first start.
    _live.minimized.addListener(_minimizedChanged);
    _translation.addListener(_translationChanged);
    unawaited(_history.load());
  }

  Future<CapturedFrame?> _readFrame({
    int afterFrameId = 0,
    ScreenRect? region,
  }) async {
    final frame = await _capture.readFrame(
      afterFrameId: afterFrameId,
      region: region,
    );
    return frame == null ? null : _lastFrame = frame;
  }

  /// One frame is translated at a time, so a new result belongs to the last.
  void _translationChanged() {
    setState(() {
      _shownFrame = _translation.result == null ? null : _lastFrame;
    });
    _recordHistory();
  }

  /// Keeps new sentences only while the user has turned history on. (SET-10)
  void _recordHistory() {
    final items = _translation.result?.items;
    if (!_saved.saveHistory ||
        items == null ||
        identical(items, _recordedItems)) {
      return;
    }
    _recordedItems = items;
    unawaited(
      _history.add([
        for (final item in items)
          (text: item.text, translatedText: item.translatedText),
      ]),
    );
  }

  void _save(AppSettings settings) {
    setState(() => _saved = settings);
    unawaited(_settingsStore.save(settings));
  }

  void _minimizedChanged() =>
      setState(() => _floating.minimized = _live.minimized.value);

  void _sessionChanged() {
    if (!_active && !_session.busy) _floating.setVisible(false);
    if (_shortcutsWanted != _active) {
      // Only on a change, so that a conflict is not retried on every frame.
      _shortcutsWanted = _active;
      _controls?.setEnabled(_active);
    }
    if (_session.busy) return;
    final failed = _session.state == TranslationState.error;
    // The region dialog closes by itself first; the error follows it.
    if (failed && _choosingRegion) return;
    if (failed && !_errorShown) {
      _showError(_session.errorCode, fromServer: _live.error is ApiException);
    }
    _errorShown = failed;
  }

  Future<void> _showError(String? code, {bool fromServer = false}) async {
    final info = StatusInfos.forError(code, fromServer: fromServer);
    if (info == StatusInfos.targetClosed) {
      // The handle may be reused by another window.
      setState(() {
        _target = null;
        _region = _selection = null;
      });
    }
    final action = await showDialog<StatusAction>(
      context: context,
      builder: (_) => StatusDialog(info: info),
    );
    if (!mounted) return;
    switch (action) {
      case StatusAction.chooseTarget:
        await _chooseTarget();
      case StatusAction.chooseRegion:
        await _translateRegion();
      case StatusAction.retry:
        await _start();
      case StatusAction.none || null:
        break;
    }
  }

  Future<void> _handleCommand(String command) async {
    if (command == 'windowClosed') {
      _floating.windowClosed();
    } else if (command == 'speech') {
      _toggleSpeech();
    } else if (command != 'start') {
      await _session.handleCommand(command);
    }
  }

  void _toggleSpeech() {
    final speech = SpeechReader.shared;
    speech.isOn ? unawaited(speech.stop()) : speech.start();
  }

  @override
  void dispose() {
    _controls?.dispose();
    _session.removeListener(_sessionChanged);
    _translation.removeListener(_translationChanged);
    _live.minimized.removeListener(_minimizedChanged);
    _floating.dispose();
    // The API client stays open: its last request deletes the server session.
    _live.dispose();
    _translation.dispose();
    _history.dispose();
    _session.dispose();
    super.dispose();
  }

  /// The dialog confirms with "번역 시작", so a choice also starts the session.
  Future<void> _chooseTarget() async {
    if (await _pickTarget()) await _start();
  }

  Future<bool> _pickTarget() async {
    final target = await showDialog<CaptureTarget>(
      context: context,
      builder: (_) => TargetDialog(
        initialTarget: _target,
        loadTargets: CaptureTargetSource(_channel).listTargets,
      ),
    );
    if (!mounted || target == null) return false;
    setState(() {
      if (target.handle != _target?.handle) _region = _selection = null;
      _target = target;
    });
    _floating.target = target.title;
    return true;
  }

  /// Asked once per run, before the first capture. (SET-12)
  Future<bool> _ensureConsent() async {
    if (!_hasConsent) {
      final agreed = await askCaptureConsent(context, TranslationMode.screen);
      if (!mounted) return false;
      _hasConsent = agreed;
    }
    return _hasConsent;
  }

  Future<void> _start() async {
    final target = _target;
    if (target == null) return _chooseTarget();
    if (!await _ensureConsent()) return;
    // A retry that fails again must be reported again.
    _errorShown = false;
    await _live.start(
      target,
      region: _region,
      options: TranslationOptions(source: _saved.source),
    );
    if (mounted && _active) await _floating.setVisible(true);
  }

  void _resetForm() {
    _save(_saved.copyWith(source: SourceLanguage.automatic));
    setState(() {
      _mode = '화면 글자';
      _region = _selection = null;
      _target = null;
    });
  }

  static SourceLanguage _sourceFrom(String label) =>
      label == '영어' ? SourceLanguage.english : SourceLanguage.automatic;

  void _changeRegion(bool enabled) {
    if (enabled) {
      _selectRegion();
    } else {
      setState(() => _region = _selection = null);
    }
  }

  /// Applies a new region at once, restarting a running translation.
  Future<void> _translateRegion() async {
    if (!await _selectRegion()) return;
    if (_active) await _session.stop();
    if (mounted) await _start();
  }

  /// Lets the user drag on live frames of the chosen window.
  Future<bool> _selectRegion() async {
    if (_target == null && !await _pickTarget()) return false;
    if (!await _ensureConsent()) return false;
    final target = _target!;
    // A running translation already captures the same window.
    final ownsCapture = !_active;
    CapturedFrame? frame;
    AppException? failure;
    Rect? selected;
    _choosingRegion = true;
    try {
      if (ownsCapture) await _capture.start(target);
      if (!mounted) return false;
      selected = await showDialog<Rect>(
        context: context,
        builder: (context) => RegionPreviewDialog(
          initialRegion: _selection,
          readFrame: () async {
            try {
              final next = await _capture.readFrame(
                afterFrameId: frame?.frameId ?? 0,
              );
              if (next != null) frame = next;
              return next;
            } on AppException catch (error) {
              failure = error;
              rethrow;
            }
          },
        ),
      );
    } on AppException catch (error) {
      failure = error;
    } finally {
      _choosingRegion = false;
      if (ownsCapture) unawaited(_stopCapture());
    }
    if (!mounted) return false;
    if (!ownsCapture && !_active) {
      // The translation ended while the dialog was open.
      _sessionChanged();
      return false;
    }
    if (failure case final failure?) {
      if (ownsCapture) unawaited(_showError(failure.code));
      return false;
    }
    final size = frame;
    if (selected == null || size == null) return false;
    final whole = selected == const Rect.fromLTWH(0, 0, 1, 1);
    final region = whole
        ? null
        : regionFromDrag(
            start: selected.topLeft,
            end: selected.bottomRight,
            viewSize: const Size(1, 1),
            frameWidth: size.frameWidth,
            frameHeight: size.frameHeight,
          );
    setState(() {
      _region = region;
      _selection = region == null ? null : selected;
    });
    return true;
  }

  Future<void> _stopCapture() async {
    try {
      await _capture.stop();
    } on AppException {
      // The next capture replaces this one.
    }
  }

  Future<void> _settings() async {
    final action = await showDialog<Object>(
      context: context,
      builder: (context) => TranslationSettingsDialog(
        initial: _translationSettings.copyWith(
          source: _source,
          saveHistory: _saved.saveHistory,
        ),
        onOpenHistory: () => Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => HistoryScreen(history: _history)),
        ),
        showDiagnostics: widget.isDevelopment && !_active && !_session.busy,
      ),
    );
    if (!mounted) return;
    if (action == settingsDiagnostics) {
      await _openDiagnostics();
    } else if (action is TranslationSettings) {
      _translationSettings = action;
      _save(
        _saved.copyWith(
          source: _sourceFrom(action.source),
          saveHistory: action.saveHistory,
        ),
      );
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
      setState(() => _controls = ControlShortcuts(onCommand: _handleCommand));
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth >= 850) {
        return ListenableBuilder(
          listenable: Listenable.merge([_session, _floating, _controls]),
          builder: (context, _) => DesktopWorkspace(
            section: _section,
            onSectionChanged: (value) => setState(() => _section = value),
            session: _session,
            source: _source,
            target: _translationSettings.target,
            captureTarget: _targetLabel,
            frame: _shownFrame,
            result: _translation.result,
            minimized: _live.minimized.value,
            onSettings: _settings,
            onSelectRegion: _translateRegion,
            onChooseTarget: _chooseTarget,
            onStart: _start,
            onFlowPreview: () => Navigator.of(context).push<void>(
              MaterialPageRoute(builder: (_) => const DesktopFlowPreview()),
            ),
            showDevelopmentPreview: widget.isDevelopment,
            onShowControls: _active ? () => _floating.setVisible(true) : null,
            controlsError: _floating.errorCode,
            shortcutsFailed: _active && _controls?.errorCode != null,
            errorNotice: _notice(),
          ),
        );
      }
      return _compact();
    },
  );

  String? get _targetLabel {
    final region = _region;
    final title = _target?.title;
    return title == null || region == null
        ? title
        : '$title · ${region.width} × ${region.height}';
  }

  Widget _compact() => ListenableBuilder(
    listenable: Listenable.merge([_session, SpeechReader.shared]),
    builder: (context, _) => CompactPopup(
      state: _session.state,
      minimized: _live.minimized.value,
      busy: _session.busy,
      original: _session.original,
      onPause: _session.pause,
      onResume: _session.resume,
      onStop: _session.stop,
      onOriginal: _session.toggleOriginal,
      speech: SpeechReader.shared.isOn,
      onSpeech: _toggleSpeech,
      source: _source,
      mode: _mode,
      hasRegion: _region != null,
      target: _target?.title,
      sentences: [
        for (final item
            in _translation.result?.items ?? const <TranslatedItem>[])
          (item.text, item.translatedText),
      ],
      latency: _translation.averageLatency,
      reused: _translation.reusedCount,
      onSourceChanged: (value) =>
          _save(_saved.copyWith(source: _sourceFrom(value))),
      onModeChanged: (value) => setState(() => _mode = value),
      onRegionChanged: _changeRegion,
      onSettings: _settings,
      onStart: _start,
      onCancel: _resetForm,
      errorNotice: _notice(),
    ),
  );

  Widget? _notice() {
    if (_session.state == TranslationState.error) {
      return StatusNotice(
        StatusInfos.forError(
          _session.errorCode,
          fromServer: _live.error is ApiException,
        ),
      );
    }
    return _live.minimized.value
        ? const StatusNotice(StatusInfos.minimized)
        : null;
  }
}

TranslateFrame get _translateWithoutServer =>
    ({
      required frameId,
      required sessionId,
      required jpegBytes,
      required options,
    }) => Future.error(
      const ApiException(
        code: ApiErrorCode.notConfigured,
        message: 'API_BASE_URL is not configured.',
      ),
    );
