import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:albino_client/features/captions/presentation/caption_controller.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/capture/presentation/capture_consent_dialog.dart';
import 'package:albino_client/features/glossary/presentation/glossary_screen.dart';
import 'package:albino_client/features/history/presentation/history_screen.dart';
import 'package:albino_client/features/overlay/overlay_poc_screen.dart';
import 'package:albino_client/features/overlay/overlay_style.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/settings/domain/app_settings.dart';
import 'package:albino_client/features/settings/domain/translation_mode.dart';
import 'package:albino_client/features/speech/speech_reader.dart';
import 'package:albino_client/features/translation/data/server_address.dart';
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
import 'package:albino_client/features/translator/translator_controller.dart';
import 'package:flutter/material.dart';

/// The sidebar and the narrowest page that fits next to it.
const _minWorkspaceWidth = 600.0;

/// Compact desktop workspace based on the popup design.
///
/// Shows [TranslatorController] and opens the dialogs that it needs answers
/// from.
class CompactTranslator extends StatefulWidget {
  const CompactTranslator({
    required this.isDevelopment,
    this.server,
    this.initialSettings = const AppSettings(),
    this.dataDirectory,
    this.translate,
    this.connectAudio,
    super.key,
  });

  final bool isDevelopment;

  /// Where requests go. Defaults to [ServerAddress.shared].
  final ServerAddress? server;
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
  late final TranslatorController _controller;
  TranslationSettings _translationSettings = const TranslationSettings();
  DesktopSection _section = DesktopSection.home;
  final _sideways = ScrollController();

  @override
  void initState() {
    super.initState();
    _controller = TranslatorController(
      onSessionFailed: _showError,
      onApplyFailed: _showApplyFailure,
      server: widget.server,
      initialSettings: widget.initialSettings,
      dataDirectory: widget.dataDirectory,
      translate: widget.translate,
      connectAudio: widget.connectAudio,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _sideways.dispose();
    super.dispose();
  }

  /// What keeps a running translation from being seen or updated, or null.
  StatusInfo? get _runningInfo => StatusInfos.forRunning(
    minimized: _controller.minimized,
    unsupported: _controller.unsupported,
    retrying: _controller.retrying,
  );

  Future<void> _showError(String? code, {required bool fromServer}) async {
    final info = StatusInfos.forError(code, fromServer: fromServer);
    if (info == StatusInfos.targetClosed) _controller.clearTarget();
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

  void _showApplyFailure(OverlayApplyFailure failure) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(switch (failure) {
          OverlayApplyFailure.colors =>
            '번역 화면에 색상을 적용하지 못했어요. 설정에서 다시 적용해 주세요.',
          OverlayApplyFailure.offset => '번역 위치를 옮기지 못했어요. 작은 제어 창에서 다시 눌러 주세요.',
        }),
      ),
    );
  }

  /// The dialog confirms with "번역 시작", so a choice also starts the session.
  Future<void> _chooseTarget() async {
    if (await _pickTarget()) await _start();
  }

  Future<bool> _pickTarget() async {
    final target = await showDialog<CaptureTarget>(
      context: context,
      builder: (_) => TargetDialog(
        initialTarget: _controller.target,
        loadTargets: _controller.loadTargets,
      ),
    );
    if (!mounted || target == null) return false;
    _controller.chooseTarget(target);
    return true;
  }

  Future<bool> _ensureConsent(TranslationMode mode) async {
    if (!_controller.needsConsent(mode)) return true;
    final agreed = await askCaptureConsent(context, mode);
    if (!mounted || !agreed) return false;
    _controller.giveConsent(mode);
    return true;
  }

  Future<void> _start() async {
    final mode = _controller.mode;
    if (mode.usesScreen && _controller.target == null) return _chooseTarget();
    if (await _ensureConsent(mode)) await _controller.start();
  }

  static SourceLanguage _sourceFrom(String label) =>
      SourceLanguage.values.firstWhere((language) => language.label == label);

  static TargetLanguage _targetFrom(String label) =>
      TargetLanguage.values.firstWhere((language) => language.label == label);

  void _changeRegion(bool enabled) {
    if (enabled) {
      _selectRegion();
    } else {
      _controller.clearRegion();
    }
  }

  /// Applies a new region at once, restarting a running translation.
  Future<void> _translateRegion() async {
    if (!await _selectRegion()) return;
    if (_controller.active) await _controller.session.stop();
    if (mounted) await _start();
  }

  /// Lets the user drag on live frames of the chosen window.
  Future<bool> _selectRegion() async {
    if (_controller.target == null && !await _pickTarget()) return false;
    if (!await _ensureConsent(TranslationMode.screen)) return false;
    return _controller.selectRegion((readFrame) async {
      if (!mounted) return null;
      return showDialog<Rect>(
        context: context,
        builder: (context) => RegionPreviewDialog(
          initialRegion: _controller.selection,
          readFrame: readFrame,
        ),
      );
    });
  }

  Future<void> _settings() async {
    final saved = _controller.settings;
    final action = await showDialog<Object>(
      context: context,
      builder: (context) => TranslationSettingsDialog(
        initial: _translationSettings.copyWith(
          source: _controller.source,
          target: saved.target.label,
          field: saved.field,
          saveHistory: saved.saveHistory,
          dualCaptions: saved.dualCaptions,
          textColor: saved.colors.text,
          backgroundColor: saved.colors.background,
          opacity: saved.colors.opacity,
        ),
        onOpenGlossary: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => GlossaryScreen(glossary: _controller.glossary),
          ),
        ),
        onOpenHistory: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => HistoryScreen(history: _controller.history),
          ),
        ),
        showDiagnostics:
            widget.isDevelopment &&
            !_controller.active &&
            !_controller.session.busy,
      ),
    );
    if (!mounted) return;
    if (action == settingsDiagnostics) {
      await _openDiagnostics();
    } else if (action is TranslationSettings) {
      _translationSettings = action;
      // The control window may have moved the translation meanwhile.
      await _controller.applySettings(
        _controller.settings.copyWith(
          source: _sourceFrom(action.source),
          target: _targetFrom(action.target),
          field: action.field,
          saveHistory: action.saveHistory,
          dualCaptions: action.dualCaptions,
          colors: OverlayColors(
            text: action.textColor,
            background: action.backgroundColor,
            opacity: action.opacity,
          ),
        ),
      );
    }
  }

  Future<void> _openDiagnostics() async {
    // The diagnostics route owns the channel's single event handler.
    _controller.detachShortcuts();
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (context) => const OverlayPocScreen()),
    );
    if (mounted) _controller.attachShortcuts();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller.broadcast,
    builder: (context, _) => LayoutBuilder(
      builder: (context, constraints) {
        // Only the workspace shows the broadcast and its stop button.
        final wide =
            constraints.maxWidth >= 850 ||
            _section == DesktopSection.broadcast ||
            _controller.broadcast.phase != null;
        return wide ? _workspace(constraints) : _compact();
      },
    ),
  );

  /// Scrolls sideways in a window that is too narrow for it.
  Widget _workspace(BoxConstraints constraints) => Scrollbar(
    controller: _sideways,
    child: SingleChildScrollView(
      controller: _sideways,
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: math.max(constraints.maxWidth, _minWorkspaceWidth),
        height: constraints.maxHeight,
        child: _desktop(),
      ),
    ),
  );

  Widget _desktop() => ListenableBuilder(
    listenable: Listenable.merge([
      _controller,
      _controller.session,
      _controller.floating,
      _controller.captions,
    ]),
    builder: (context, _) => DesktopWorkspace(
      section: _section,
      onSectionChanged: (value) => setState(() => _section = value),
      session: _controller.session,
      mode: _controller.mode,
      onModeChanged: _controller.setMode,
      captions: _controller.captions,
      videoCaptions: _controller.videoCaptions,
      broadcast: _controller.broadcast,
      loadTargets: _controller.loadTargets,
      source: _controller.sourceLabel,
      target: _controller.settings.target.label,
      captureTarget: _controller.targetLabel,
      frame: _controller.shownFrame,
      result: _controller.translation.result,
      waiting: StatusInfos.waitingLabel(_runningInfo),
      onSettings: _settings,
      onSelectRegion: _translateRegion,
      onChooseTarget: _chooseTarget,
      onStart: _start,
      onFlowPreview: () => Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const DesktopFlowPreview()),
      ),
      showDevelopmentPreview: widget.isDevelopment,
      onShowControls: _controller.active
          ? () => _controller.floating.setVisible(true)
          : null,
      controlsError: _controller.floating.errorCode,
      shortcutsFailed: _controller.shortcutsFailed,
      errorNotice: _notice(),
    ),
  );

  Widget _compact() => ListenableBuilder(
    listenable: Listenable.merge([
      _controller,
      _controller.session,
      SpeechReader.shared,
    ]),
    builder: (context, _) {
      final session = _controller.session;
      final translation = _controller.translation;
      final mode = _controller.mode;
      return CompactPopup(
        state: session.state,
        waiting: StatusInfos.waitingLabel(_runningInfo),
        busy: session.busy,
        original: session.original,
        onPause: session.pause,
        onResume: session.resume,
        onStop: session.stop,
        onOriginal: session.toggleOriginal,
        speech: SpeechReader.shared.isOn,
        onSpeech: _controller.toggleSpeech,
        source: _controller.source,
        targetLanguage: _controller.settings.target.label,
        languages: _controller.languages,
        mode: mode,
        captions: mode.usesAudio
            ? CaptionCard(
                captions: _controller.captions,
                video: _controller.videoCaptions,
                state: session.state,
              )
            : null,
        hasRegion: _controller.region != null,
        target: _controller.targetTitle,
        sentences: mode.usesScreen
            ? [
                for (final item
                    in translation.result?.items ?? const <TranslatedItem>[])
                  (item.text, item.translatedText),
              ]
            : null,
        latency: translation.averageLatency,
        reused: translation.reusedCount,
        onSourceChanged: (value) => _controller.setSource(_sourceFrom(value)),
        onModeChanged: _controller.setMode,
        onRegionChanged: _changeRegion,
        onSettings: _settings,
        onStart: _start,
        onCancel: _controller.reset,
        errorNotice: _notice(),
      );
    },
  );

  Widget? _notice() {
    if (_controller.session.state == TranslationState.error) {
      return StatusNotice(
        StatusInfos.forError(
          _controller.session.errorCode,
          fromServer: _controller.failedByServer,
        ),
      );
    }
    final info = _runningInfo;
    return info == null ? null : StatusNotice(info);
  }
}
