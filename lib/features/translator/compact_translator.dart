import 'dart:async';
import 'dart:io';

import 'package:albino_client/core/errors/app_exception.dart';
import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/broadcast/broadcast_controller.dart';
import 'package:albino_client/features/captions/data/audio_stream_api.dart';
import 'package:albino_client/features/captions/data/system_audio_source.dart';
import 'package:albino_client/features/captions/domain/caption.dart';
import 'package:albino_client/features/captions/presentation/caption_controller.dart';
import 'package:albino_client/features/captions/presentation/video_captions.dart';
import 'package:albino_client/features/capture/data/capture_session.dart';
import 'package:albino_client/features/capture/data/capture_target_source.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/capture/domain/captured_frame.dart';
import 'package:albino_client/features/capture/presentation/capture_consent_dialog.dart';
import 'package:albino_client/features/capture/presentation/region_picker.dart';
import 'package:albino_client/features/glossary/presentation/glossary_controller.dart';
import 'package:albino_client/features/glossary/presentation/glossary_screen.dart';
import 'package:albino_client/features/history/presentation/history_controller.dart';
import 'package:albino_client/features/history/presentation/history_screen.dart';
import 'package:albino_client/features/overlay/control_shortcuts.dart';
import 'package:albino_client/features/overlay/floating_controls.dart';
import 'package:albino_client/features/overlay/live_translation.dart';
import 'package:albino_client/features/overlay/overlay_offset.dart';
import 'package:albino_client/features/overlay/overlay_poc_screen.dart';
import 'package:albino_client/features/overlay/overlay_style.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/settings/data/settings_store.dart';
import 'package:albino_client/features/settings/domain/app_settings.dart';
import 'package:albino_client/features/settings/domain/translation_mode.dart';
import 'package:albino_client/features/speech/speech_reader.dart';
import 'package:albino_client/features/translation/data/screen_translation_api.dart';
import 'package:albino_client/features/translation/data/server_token_store.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:albino_client/features/translation/domain/translation_result.dart';
import 'package:albino_client/features/translation/presentation/translation_controller.dart';
import 'package:albino_client/features/translator/caption_card.dart';
import 'package:albino_client/features/translator/compact_popup.dart';
import 'package:albino_client/features/translator/desktop_flow_preview.dart';
import 'package:albino_client/features/translator/desktop_workspace.dart';
import 'package:albino_client/features/translator/status_card.dart';
import 'package:albino_client/features/translator/target_dialog.dart';
import 'package:albino_client/features/translator/translation_preview.dart';
import 'package:albino_client/features/translator/translation_settings.dart';
import 'package:flutter/material.dart';

/// Languages the server can tell apart. Other codes are not shown.
const _languageNames = {
  'en': '영어',
  'ja': '일본어',
  'zh': '중국어',
  'ko': '한국어',
  'ru': '러시아어',
  'ar': '아랍어',
  'th': '태국어',
  'el': '그리스어',
};

/// Compact desktop workspace based on the popup design.
class CompactTranslator extends StatefulWidget {
  const CompactTranslator({
    required this.isDevelopment,
    this.apiBaseUrl,
    this.initialSettings = const AppSettings(),
    this.dataDirectory,
    this.translate,
    this.connectAudio,
    super.key,
  });

  final bool isDevelopment;
  final Uri? apiBaseUrl;
  final AppSettings initialSettings;

  /// Where settings and history are kept, or null to keep nothing.
  final Directory? dataDirectory;

  /// Replaces the translation server in tests.
  final TranslateFrame? translate;

  /// Replaces the caption server in tests.
  final ConnectAudioStream? connectAudio;

  @override
  State<CompactTranslator> createState() => _CompactTranslatorState();
}

class _CompactTranslatorState extends State<CompactTranslator> {
  final _channel = NativeChannel();
  final _session = TranslationSession();
  late final _capture = CaptureSession(_channel);
  late final _api = _createApi();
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
  late final _captions = CaptionController(
    audio: SystemAudioSource(_channel),
    connect: widget.connectAudio ?? _connectAudio,
  );
  late final _videoCaptions = VideoCaptions(_captions);
  late final _broadcast = BroadcastController(channel: _channel);
  late final StreamSubscription<TranslationCommand> _commands;
  late final _floating = FloatingControls(_session);
  ControlShortcuts? _controls;
  late final _settingsStore = SettingsStore(widget.dataDirectory);
  late final _history = HistoryController(widget.dataDirectory);
  late final _glossary = GlossaryController(widget.dataDirectory);
  late AppSettings _saved = widget.initialSettings;
  List<TranslatedItem>? _recordedItems;
  Caption? _recordedCaption;
  TranslationSettings _translationSettings = const TranslationSettings();
  ScreenRect? _region;

  /// The dragged part of the frame that [_region] was made from.
  Rect? _selection;
  CaptureTarget? _target;
  CapturedFrame? _lastFrame;
  CapturedFrame? _shownFrame;
  bool _hasScreenConsent = false;
  bool _hasAudioConsent = false;
  bool _choosingRegion = false;
  bool _errorShown = false;
  bool _shortcutsWanted = false;
  bool _colorsFailed = false;
  DesktopSection _section = DesktopSection.home;

  String get _source =>
      _saved.source == SourceLanguage.english ? '영어' : '자동 감지 · 영어';

  TranslationMode get _mode => _saved.mode;

  /// While translating, automatic detection shows what was found, not the option.
  String get _sourceLabel {
    // The server recognizes English speech only.
    if (!_mode.usesScreen) return '영어';
    if (!_active || _source == '영어') return _source;
    final name = _languageNames[_translation.result?.detectedLanguage];
    return name == null ? '자동 감지' : '자동 감지 · $name';
  }

  bool get _active =>
      _session.state == TranslationState.running ||
      _session.state == TranslationState.paused;

  @override
  void initState() {
    super.initState();
    _controls = ControlShortcuts(onCommand: _handleCommand);
    _session.addListener(_sessionChanged);
    _commands = _session.commands.listen(_captionCommand);
    _captions.addListener(_recordCaption);
    // Created here so that it follows the session from the first start.
    _live.minimized.addListener(_targetChanged);
    _live.unsupported.addListener(_targetChanged);
    _translation.addListener(_translationChanged);
    unawaited(_history.load());
    unawaited(_glossary.load());
    // A fresh renderer already uses the default colors.
    if (_saved.colors != const OverlayColors()) unawaited(_applyColors());
    if (_saved.offset != const OverlayOffset()) unawaited(_applyOffset());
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
    _broadcast.showTranslation(_translation.result);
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

  void _recordCaption() {
    final caption = _captions.finals.lastOrNull;
    final translatedText = caption?.translatedText;
    if (!_saved.saveHistory ||
        caption == null ||
        translatedText == null ||
        identical(caption, _recordedCaption)) {
      return;
    }
    _recordedCaption = caption;
    unawaited(
      _history.add([(text: caption.text, translatedText: translatedText)]),
    );
  }

  ScreenTranslationApi? _createApi() {
    final baseUrl = widget.apiBaseUrl;
    return baseUrl == null
        ? null
        : ScreenTranslationApi(
            baseUrl: baseUrl,
            readToken: () => ServerTokenStore.shared.tokenFor(baseUrl),
          );
  }

  Future<AudioConnection> _connectAudio(TargetLanguage target) async {
    final baseUrl = widget.apiBaseUrl;
    if (baseUrl == null) throw _serverNotConfigured;
    return AudioStreamApi(
      baseUrl: baseUrl,
      token: ServerTokenStore.shared.tokenFor(baseUrl),
    ).connect(target);
  }

  /// Captions follow the session, but their failure never ends it. (ERR-06)
  void _captionCommand(TranslationCommand command) {
    switch (command) {
      case TranslationCommand.start:
        if (!_mode.usesAudio) return;
        final target = _mode.usesScreen ? _target : null;
        _videoCaptions
          ..showOriginal = _saved.dualCaptions
          ..visible = true
          ..targetHandle = target?.kind == CaptureTargetKind.window
              ? target?.handle
              : null;
        _captions.start();
      case TranslationCommand.pause:
        _captions.pause();
      case TranslationCommand.resume:
        _captions.resume();
      case TranslationCommand.stop:
        _captions.stop();
    }
  }

  void _save(AppSettings settings) {
    setState(() => _saved = settings);
    unawaited(_settingsStore.save(settings));
  }

  void _targetChanged() => setState(() {
    _floating
      ..minimized = _live.minimized.value
      ..unsupported = _live.unsupported.value;
  });

  /// What keeps a running translation from being seen, or null.
  StatusInfo? get _runningInfo => StatusInfos.forRunning(
    minimized: _live.minimized.value,
    unsupported: _live.unsupported.value,
  );

  void _sessionChanged() {
    if (!_active && !_session.busy) _floating.setVisible(false);
    if (_shortcutsWanted != _active) {
      // Only on a change, so that a conflict is not retried on every frame.
      _shortcutsWanted = _active;
      _controls?.setEnabled(_active);
    }
    if (_active && _mode == TranslationMode.both) {
      _videoCaptions.visible = _session.overlayVisible;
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
      case StatusAction.openSettings:
        await _settings();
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
    } else if (OverlayMove.fromCommand(command) case final move?) {
      // Nothing is drawn over a window while only the sound is translated.
      if (!_mode.usesScreen) return;
      _save(_saved.copyWith(offset: _saved.offset.moved(move)));
      await _applyOffset();
    } else if (!_mode.usesScreen && command == 'original') {
      // Captions do not cover anything that could be shown instead.
    } else if (!_mode.usesScreen && command == 'visibility') {
      if (_active) _videoCaptions.visible = !_videoCaptions.visible;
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
    unawaited(_commands.cancel());
    _videoCaptions.dispose();
    _captions.dispose();
    _broadcast.dispose();
    _session.removeListener(_sessionChanged);
    _translation.removeListener(_translationChanged);
    _live.minimized.removeListener(_targetChanged);
    _live.unsupported.removeListener(_targetChanged);
    _floating.dispose();
    // The API client stays open: its last request deletes the server session.
    _live.dispose();
    _translation.dispose();
    _history.dispose();
    _glossary.dispose();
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

  /// Asked once per run for the screen and for the sound, before the first
  /// capture of each. (SET-12)
  Future<bool> _ensureConsent(TranslationMode mode) async {
    if ((!mode.usesScreen || _hasScreenConsent) &&
        (!mode.usesAudio || _hasAudioConsent)) {
      return true;
    }
    final agreed = await askCaptureConsent(context, mode);
    if (!mounted || !agreed) return false;
    _hasScreenConsent = _hasScreenConsent || mode.usesScreen;
    _hasAudioConsent = _hasAudioConsent || mode.usesAudio;
    return true;
  }

  Future<void> _start() async {
    final mode = _mode;
    final target = _target;
    if (mode.usesScreen && target == null) return _chooseTarget();
    if (!await _ensureConsent(mode)) return;
    // A retry that fails again must be reported again.
    _errorShown = false;
    if (mode.usesScreen) {
      _floating.target = target!.title;
      await _live.start(
        target,
        region: _region,
        options: TranslationOptions(
          source: _saved.source,
          field: _saved.field,
          glossary: _glossary.terms,
        ),
      );
    } else {
      // No window is captured or covered; captions start with the session.
      _floating.target = _soundTarget;
      await _session.start(useMock: false, showOverlay: false);
    }
    if (mounted && _active) await _floating.setVisible(true);
  }

  void _resetForm() {
    _save(
      _saved.copyWith(
        source: SourceLanguage.automatic,
        mode: TranslationMode.screen,
      ),
    );
    setState(() {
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
    if (!await _ensureConsent(TranslationMode.screen)) return false;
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
          field: _saved.field,
          saveHistory: _saved.saveHistory,
          dualCaptions: _saved.dualCaptions,
          textColor: _saved.colors.text,
          backgroundColor: _saved.colors.background,
          opacity: _saved.colors.opacity,
        ),
        onOpenGlossary: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => GlossaryScreen(glossary: _glossary),
          ),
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
      final colors = OverlayColors(
        text: action.textColor,
        background: action.backgroundColor,
        opacity: action.opacity,
      );
      final changed = colors != _saved.colors || _colorsFailed;
      _save(
        _saved.copyWith(
          source: _sourceFrom(action.source),
          field: action.field,
          saveHistory: action.saveHistory,
          dualCaptions: action.dualCaptions,
          colors: colors,
        ),
      );
      _videoCaptions.showOriginal = action.dualCaptions;
      if (changed) await _applyColors();
    }
  }

  Future<void> _applyColors() async {
    try {
      await _saved.colors.apply(_channel);
      _colorsFailed = false;
    } on NativePlatformException {
      _colorsFailed = true;
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('번역 화면에 색상을 적용하지 못했어요. 설정에서 다시 적용해 주세요.')),
      );
    }
  }

  Future<void> _applyOffset() async {
    try {
      await _saved.offset.apply(_channel);
    } on NativePlatformException {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('번역 위치를 옮기지 못했어요. 작은 제어 창에서 다시 눌러 주세요.')),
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
          listenable: Listenable.merge([
            _session,
            _floating,
            _controls,
            _captions,
          ]),
          builder: (context, _) => DesktopWorkspace(
            section: _section,
            onSectionChanged: (value) => setState(() => _section = value),
            session: _session,
            mode: _mode,
            onModeChanged: (mode) => _save(_saved.copyWith(mode: mode)),
            captions: _captions,
            videoCaptions: _videoCaptions,
            broadcast: _broadcast,
            loadTargets: CaptureTargetSource(_channel).listTargets,
            source: _sourceLabel,
            target: _translationSettings.target,
            captureTarget: _targetLabel,
            frame: _shownFrame,
            result: _translation.result,
            waiting: _runningInfo != null,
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
    if (!_mode.usesScreen) return _soundTarget;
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
      waiting: _runningInfo != null,
      busy: _session.busy,
      original: _session.original,
      onPause: _session.pause,
      onResume: _session.resume,
      onStop: _session.stop,
      onOriginal: _session.toggleOriginal,
      speech: SpeechReader.shared.isOn,
      onSpeech: _toggleSpeech,
      source: _source,
      languages: '$_sourceLabel → ${_translationSettings.target}',
      mode: _mode,
      captions: _mode.usesAudio
          ? CaptionCard(
              captions: _captions,
              video: _videoCaptions,
              state: _session.state,
            )
          : null,
      hasRegion: _region != null,
      target: _mode.usesScreen ? _target?.title : _soundTarget,
      sentences: _mode.usesScreen
          ? [
              for (final item
                  in _translation.result?.items ?? const <TranslatedItem>[])
                (item.text, item.translatedText),
            ]
          : null,
      latency: _translation.averageLatency,
      reused: _translation.reusedCount,
      onSourceChanged: (value) =>
          _save(_saved.copyWith(source: _sourceFrom(value))),
      onModeChanged: (mode) => _save(_saved.copyWith(mode: mode)),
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
    final info = _runningInfo;
    return info == null ? null : StatusNotice(info);
  }
}

TranslateFrame get _translateWithoutServer =>
    ({
      required frameId,
      required sessionId,
      required jpegBytes,
      required options,
    }) => Future.error(_serverNotConfigured);

const _serverNotConfigured = ApiException(
  code: ApiErrorCode.notConfigured,
  message: 'API_BASE_URL is not configured.',
);

/// Shown in place of a window when only the sound is translated.
const _soundTarget = 'PC 소리';
