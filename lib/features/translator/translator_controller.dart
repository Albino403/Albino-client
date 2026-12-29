import 'dart:async';
import 'dart:io';
import 'dart:ui';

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
import 'package:albino_client/features/capture/presentation/region_picker.dart';
import 'package:albino_client/features/glossary/presentation/glossary_controller.dart';
import 'package:albino_client/features/history/presentation/history_controller.dart';
import 'package:albino_client/features/overlay/control_shortcuts.dart';
import 'package:albino_client/features/overlay/floating_controls.dart';
import 'package:albino_client/features/overlay/live_translation.dart';
import 'package:albino_client/features/overlay/overlay_offset.dart';
import 'package:albino_client/features/overlay/overlay_style.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/overlay/unsupported_screen.dart';
import 'package:albino_client/features/settings/data/settings_store.dart';
import 'package:albino_client/features/settings/domain/app_settings.dart';
import 'package:albino_client/features/settings/domain/translation_mode.dart';
import 'package:albino_client/features/speech/speech_reader.dart';
import 'package:albino_client/features/translation/data/screen_translation_api.dart';
import 'package:albino_client/features/translation/data/server_address.dart';
import 'package:albino_client/features/translation/data/server_token_store.dart';
import 'package:albino_client/features/translation/domain/screen_translation.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:albino_client/features/translation/domain/translation_result.dart';
import 'package:albino_client/features/translation/presentation/translation_controller.dart';
import 'package:flutter/foundation.dart';

/// Languages the server can tell apart. Other codes are not shown.
const _languageNames = {
  // The server tells scripts apart, so French or German lines also come as en.
  'en': '영어 등',
  'ja': '일본어',
  'zh': '중국어',
  'ko': '한국어',
  'ru': '러시아어',
  'ar': '아랍어',
  'th': '태국어',
  'el': '그리스어',
};

/// Shown in place of a window when only the sound is translated.
const _soundTarget = 'PC 소리';

/// A saved choice that the native overlay did not accept.
enum OverlayApplyFailure { colors, offset }

/// Lets the user drag a region, in fractions of the frame, on live frames.
typedef AskRegion =
    Future<Rect?> Function(Future<CapturedFrame?> Function() readFrame);

/// Owns the personal translation: its session, choices and saved data.
///
/// The screen shows the state and asks the user; nothing here opens a dialog.
final class TranslatorController extends ChangeNotifier {
  TranslatorController({
    required this.onSessionFailed,
    required this.onApplyFailed,
    ServerAddress? server,
    AppSettings initialSettings = const AppSettings(),
    Directory? dataDirectory,
    TranslateFrame? translate,
    ConnectAudioStream? connectAudio,
  }) : _server = server ?? ServerAddress.shared,
       _settings = initialSettings,
       _settingsStore = SettingsStore(dataDirectory),
       history = HistoryController(dataDirectory),
       glossary = GlossaryController(dataDirectory) {
    translation = TranslationController(
      readFrame: _readFrame,
      translate: translate ?? _translateWithServer,
      deleteSession: translate == null ? _deleteSession : (_) async {},
    );
    captions = CaptionController(
      audio: SystemAudioSource(_channel),
      connect: connectAudio ?? _connectAudio,
    );
    attachShortcuts();
    session.addListener(_sessionChanged);
    _commands = session.commands.listen(_captionCommand);
    captions.addListener(_recordCaption);
    // Created here so that it follows the session from the first start.
    _live.minimized.addListener(_targetChanged);
    _live.unsupported.addListener(_targetChanged);
    _live.retrying.addListener(_targetChanged);
    translation.addListener(_translationChanged);
    unawaited(history.load());
    unawaited(glossary.load());
    // A fresh renderer already uses the default colors.
    if (_settings.colors != const OverlayColors()) unawaited(_applyColors());
    if (_settings.offset != const OverlayOffset()) unawaited(_applyOffset());
  }

  /// Called once for each failure that needs an answer from the user.
  final void Function(String? code, {required bool fromServer}) onSessionFailed;
  final void Function(OverlayApplyFailure failure) onApplyFailed;

  /// 설정에서 주소를 바꾸면 다음 요청부터 새 주소로 보낸다 (#129).
  final ServerAddress _server;
  ScreenTranslationApi? _api;
  final SettingsStore _settingsStore;
  final HistoryController history;
  final GlossaryController glossary;

  final _channel = NativeChannel();
  final session = TranslationSession();
  late final _capture = CaptureSession(_channel);
  late final TranslationController translation;
  late final CaptionController captions;
  late final _live = LiveTranslation(
    session: session,
    translation: translation,
    capture: _capture,
  );
  late final videoCaptions = VideoCaptions(captions);
  late final broadcast = BroadcastController(channel: _channel);
  late final floating = FloatingControls(session);
  late final StreamSubscription<TranslationCommand> _commands;
  ControlShortcuts? _shortcuts;

  AppSettings _settings;
  List<TranslatedItem>? _recordedItems;
  Caption? _recordedCaption;
  ScreenRect? _region;
  Rect? _selection;
  CaptureTarget? _target;
  CapturedFrame? _lastFrame;
  CapturedFrame? _shownFrame;
  bool _hasScreenConsent = false;
  bool _hasAudioConsent = false;
  bool _choosingRegion = false;
  bool _failureReported = false;
  bool _shortcutsWanted = false;
  bool _colorsFailed = false;
  bool _disposed = false;

  AppSettings get settings => _settings;

  TranslationMode get mode => _settings.mode;

  CaptureTarget? get target => _target;

  /// The part of the target to translate, or null for all of it.
  ScreenRect? get region => _region;

  /// The dragged part of the frame that [region] was made from.
  Rect? get selection => _selection;

  /// The frame that the current translation result belongs to.
  CapturedFrame? get shownFrame => _shownFrame;

  bool get minimized => _live.minimized.value;

  UnsupportedScreen? get unsupported => _live.unsupported.value;

  /// Whether a failed request is being sent again.
  bool get retrying => _live.retrying.value;

  /// Whether the last session was ended by the translation server.
  bool get failedByServer => _live.error is ApiException;

  bool get shortcutsFailed => active && _shortcuts?.errorCode != null;

  bool get active =>
      session.state == TranslationState.running ||
      session.state == TranslationState.paused;

  /// The chosen language option.
  String get source => _settings.source.label;

  /// While translating, automatic detection shows what was found, not the option.
  String get sourceLabel {
    // The server recognizes English speech only.
    if (!mode.usesScreen) return '영어';
    if (!active || _settings.source != SourceLanguage.automatic) return source;
    final name = _languageNames[translation.result?.detectedLanguage];
    return name == null ? source : '$source · $name';
  }

  String get languages => '$sourceLabel → ${_settings.target.label}';

  String? get targetTitle => mode.usesScreen ? _target?.title : _soundTarget;

  /// [targetTitle] with the size of the chosen region.
  String? get targetLabel {
    final region = _region;
    final title = targetTitle;
    return !mode.usesScreen || title == null || region == null
        ? title
        : '$title · ${region.width} × ${region.height}';
  }

  Future<List<CaptureTarget>> loadTargets() =>
      CaptureTargetSource(_channel).listTargets();

  void _notify() {
    if (_disposed) return;
    floating.languages = languages;
    notifyListeners();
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
    _shownFrame = translation.result == null ? null : _lastFrame;
    _notify();
    broadcast.showTranslation(translation.result);
    _recordHistory();
  }

  /// Keeps new sentences only while the user has turned history on. (SET-10)
  void _recordHistory() {
    final items = translation.result?.items;
    if (!_settings.saveHistory ||
        items == null ||
        identical(items, _recordedItems)) {
      return;
    }
    _recordedItems = items;
    unawaited(
      history.add([
        for (final item in items)
          (text: item.text, translatedText: item.translatedText),
      ]),
    );
  }

  void _recordCaption() {
    final caption = captions.finals.lastOrNull;
    final translatedText = caption?.translatedText;
    if (!_settings.saveHistory ||
        caption == null ||
        translatedText == null ||
        identical(caption, _recordedCaption)) {
      return;
    }
    _recordedCaption = caption;
    unawaited(
      history.add([(text: caption.text, translatedText: translatedText)]),
    );
  }

  /// 지금 서버 주소의 API. 주소가 바뀌었으면 새로 만든다.
  ScreenTranslationApi? _currentApi() {
    final baseUrl = _server.current;
    if (_api?.baseUrl == baseUrl) return _api;
    _api?.close();
    return _api = baseUrl == null
        ? null
        : ScreenTranslationApi(
            baseUrl: baseUrl,
            readToken: () => ServerTokenStore.shared.tokenFor(baseUrl),
          );
  }

  Future<ScreenTranslation> _translateWithServer({
    required String frameId,
    required String sessionId,
    required Uint8List jpegBytes,
    required TranslationOptions options,
  }) => (_currentApi()?.translate ?? _translateWithoutServer)(
    frameId: frameId,
    sessionId: sessionId,
    jpegBytes: jpegBytes,
    options: options,
  );

  Future<void> _deleteSession(String sessionId) async =>
      _currentApi()?.deleteSession(sessionId);

  Future<AudioConnection> _connectAudio(TargetLanguage target) async {
    final baseUrl = _server.current;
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
        if (!mode.usesAudio) return;
        final target = mode.usesScreen ? _target : null;
        videoCaptions
          ..showOriginal = _settings.dualCaptions
          ..visible = true
          ..targetHandle = target?.kind == CaptureTargetKind.window
              ? target?.handle
              : null;
        captions.start(target: _settings.target);
      case TranslationCommand.pause:
        captions.pause();
      case TranslationCommand.resume:
        captions.resume();
      case TranslationCommand.stop:
        captions.stop();
    }
  }

  void _save(AppSettings settings) {
    _settings = settings;
    _notify();
    unawaited(_settingsStore.save(settings));
  }

  void setMode(TranslationMode mode) => _save(_settings.copyWith(mode: mode));

  void setSource(SourceLanguage source) => _save(
    _settings.copyWith(
      source: source,
      // A language is not translated to itself.
      target: source.code == _settings.target.code
          ? _settings.target.other
          : null,
    ),
  );

  /// The server refuses to translate into the source language, so such a
  /// choice is sent as automatic detection, which keeps those lines as they
  /// are. (#136)
  SourceLanguage get _requestSource =>
      _settings.source.code == _settings.target.code
      ? SourceLanguage.automatic
      : _settings.source;

  /// Saves the choices of the settings dialog and applies them at once.
  Future<void> applySettings(AppSettings settings) async {
    final changed = settings.colors != _settings.colors || _colorsFailed;
    _save(settings);
    videoCaptions.showOriginal = settings.dualCaptions;
    if (changed) await _applyColors();
  }

  Future<void> _applyColors() async {
    try {
      await _settings.colors.apply(_channel);
      _colorsFailed = false;
    } on NativePlatformException {
      _colorsFailed = true;
      if (!_disposed) onApplyFailed(OverlayApplyFailure.colors);
    }
  }

  Future<void> _applyOffset() async {
    try {
      await _settings.offset.apply(_channel);
    } on NativePlatformException {
      if (!_disposed) onApplyFailed(OverlayApplyFailure.offset);
    }
  }

  void _targetChanged() {
    floating
      ..minimized = minimized
      ..unsupported = unsupported
      ..retrying = retrying;
    _notify();
  }

  void _sessionChanged() {
    if (!active && !session.busy) floating.setVisible(false);
    if (_shortcutsWanted != active) {
      // Only on a change, so that a conflict is not retried on every frame.
      _shortcutsWanted = active;
      _shortcuts?.setEnabled(active);
    }
    if (active && mode == TranslationMode.both) {
      videoCaptions.visible = session.overlayVisible;
    }
    if (session.busy) return;
    final failed = session.state == TranslationState.error;
    // The region dialog closes by itself first; the error follows it.
    if (failed && _choosingRegion) return;
    if (failed && !_failureReported) {
      onSessionFailed(session.errorCode, fromServer: failedByServer);
    }
    _failureReported = failed;
  }

  Future<void> _handleCommand(String command) async {
    if (command == 'windowClosed') {
      floating.windowClosed();
    } else if (command == 'speech') {
      toggleSpeech();
    } else if (OverlayMove.fromCommand(command) case final move?) {
      // Nothing is drawn over a window while only the sound is translated.
      if (!mode.usesScreen) return;
      _save(_settings.copyWith(offset: _settings.offset.moved(move)));
      await _applyOffset();
    } else if (!mode.usesScreen && command == 'original') {
      // Captions do not cover anything that could be shown instead.
    } else if (!mode.usesScreen && command == 'visibility') {
      if (active) videoCaptions.visible = !videoCaptions.visible;
    } else if (command != 'start') {
      await session.handleCommand(command);
    }
  }

  void toggleSpeech() {
    final speech = SpeechReader.shared;
    speech.isOn ? unawaited(speech.stop()) : speech.start();
  }

  /// Receives commands of the control window and the global shortcuts.
  void attachShortcuts() {
    if (_disposed) return;
    _shortcuts = ControlShortcuts(onCommand: _handleCommand)
      ..addListener(_notify);
    _notify();
  }

  /// Frees the channel's single event handler for another owner.
  void detachShortcuts() {
    _shortcuts?.dispose();
    _shortcuts = null;
  }

  void chooseTarget(CaptureTarget target) {
    if (target.handle != _target?.handle) _region = _selection = null;
    _target = target;
    _notify();
    floating.target = target.title;
  }

  /// Also clears the region. The handle of a closed window may be reused.
  void clearTarget() {
    _target = null;
    clearRegion();
  }

  void clearRegion() {
    _region = _selection = null;
    _notify();
  }

  void reset() {
    _save(
      _settings.copyWith(
        source: SourceLanguage.automatic,
        mode: TranslationMode.screen,
      ),
    );
    clearTarget();
  }

  /// Asked once per run for the screen and for the sound, before the first
  /// capture of each. (SET-12)
  bool needsConsent(TranslationMode mode) =>
      (mode.usesScreen && !_hasScreenConsent) ||
      (mode.usesAudio && !_hasAudioConsent);

  void giveConsent(TranslationMode mode) {
    _hasScreenConsent = _hasScreenConsent || mode.usesScreen;
    _hasAudioConsent = _hasAudioConsent || mode.usesAudio;
  }

  /// Does nothing without the consent and the target that [mode] needs.
  Future<void> start() async {
    final target = _target;
    if (needsConsent(mode) || (mode.usesScreen && target == null)) return;
    // A retry that fails again must be reported again.
    _failureReported = false;
    if (mode.usesScreen) {
      floating.target = target!.title;
      await _live.start(
        target,
        region: _region,
        options: TranslationOptions(
          source: _requestSource,
          target: _settings.target,
          field: _settings.field,
          // The user's terms are Korean translations.
          glossary: _settings.target == TargetLanguage.korean
              ? glossary.terms
              : const [],
        ),
      );
    } else {
      // No window is captured or covered; captions start with the session.
      floating.target = _soundTarget;
      await session.start(useMock: false, showOverlay: false);
    }
    if (!_disposed && active) await floating.setVisible(true);
  }

  /// Returns whether [ask] ended with a choice. Does nothing without consent
  /// and a target.
  Future<bool> selectRegion(AskRegion ask) async {
    final target = _target;
    if (target == null || needsConsent(TranslationMode.screen)) return false;
    // A running translation already captures the same window.
    final ownsCapture = !active;
    CapturedFrame? frame;
    AppException? failure;
    Rect? selected;
    _choosingRegion = true;
    try {
      if (ownsCapture) await _capture.start(target);
      if (_disposed) return false;
      selected = await ask(() async {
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
      });
    } on AppException catch (error) {
      failure = error;
    } finally {
      _choosingRegion = false;
      if (ownsCapture) unawaited(_stopCapture());
    }
    if (_disposed) return false;
    if (!ownsCapture && !active) {
      // The translation ended while the user was choosing.
      _sessionChanged();
      return false;
    }
    if (failure case final failure?) {
      if (ownsCapture) onSessionFailed(failure.code, fromServer: false);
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
    _region = region;
    _selection = region == null ? null : selected;
    _notify();
    return true;
  }

  Future<void> _stopCapture() async {
    try {
      await _capture.stop();
    } on AppException {
      // The next capture replaces this one.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    detachShortcuts();
    unawaited(_commands.cancel());
    videoCaptions.dispose();
    captions.dispose();
    broadcast.dispose();
    session.removeListener(_sessionChanged);
    translation.removeListener(_translationChanged);
    _live.minimized.removeListener(_targetChanged);
    _live.unsupported.removeListener(_targetChanged);
    _live.retrying.removeListener(_targetChanged);
    floating.dispose();
    // The API client stays open: its last request deletes the server session.
    _live.dispose();
    translation.dispose();
    history.dispose();
    glossary.dispose();
    session.dispose();
    super.dispose();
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
