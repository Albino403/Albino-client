import 'dart:async';
import 'dart:io';

import 'package:albino_client/app/home_screen.dart';
import 'package:albino_client/core/config/app_config.dart';
import 'package:albino_client/core/constants/app_constants.dart';
import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/theme/app_theme.dart';
import 'package:albino_client/features/captions/data/audio_stream_api.dart';
import 'package:albino_client/features/captions/data/system_audio_source.dart';
import 'package:albino_client/features/captions/domain/caption.dart';
import 'package:albino_client/features/captions/presentation/caption_controller.dart';
import 'package:albino_client/features/captions/presentation/caption_screen.dart';
import 'package:albino_client/features/capture/data/capture_session.dart';
import 'package:albino_client/features/capture/data/capture_target_source.dart';
import 'package:albino_client/features/capture/presentation/capture_consent_dialog.dart';
import 'package:albino_client/features/capture/presentation/capture_controller.dart';
import 'package:albino_client/features/capture/presentation/capture_screen.dart';
import 'package:albino_client/features/history/presentation/history_controller.dart';
import 'package:albino_client/features/history/presentation/history_screen.dart';
import 'package:albino_client/features/overlay/overlay_poc_screen.dart';
import 'package:albino_client/features/settings/data/settings_store.dart';
import 'package:albino_client/features/settings/domain/app_settings.dart';
import 'package:albino_client/features/settings/domain/translation_mode.dart';
import 'package:albino_client/features/translation/data/screen_translation_api.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:albino_client/features/translation/domain/translation_result.dart';
import 'package:albino_client/features/translation/presentation/translation_controller.dart';
import 'package:flutter/material.dart';

class AlbinoApp extends StatelessWidget {
  const AlbinoApp({
    required this.config,
    this.initialSettings = const AppSettings(),
    this.dataDirectory,
    super.key,
  });

  final AppConfig config;
  final AppSettings initialSettings;

  /// 설정과 기록을 둘 폴더. null이면 저장하지 않는다.
  final Directory? dataDirectory;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: config.environment == AppEnvironment.production
          ? AppConstants.appName
          : '${AppConstants.appName} (Development)',
      theme: AppTheme.light(),
      home: _AppHome(
        config: config,
        initialSettings: initialSettings,
        dataDirectory: dataDirectory,
      ),
    );
  }
}

/// 캡처와 번역 객체를 앱이 실행되는 동안 소유한다.
class _AppHome extends StatefulWidget {
  const _AppHome({
    required this.config,
    required this.initialSettings,
    required this.dataDirectory,
  });

  final AppConfig config;
  final AppSettings initialSettings;
  final Directory? dataDirectory;

  @override
  State<_AppHome> createState() => _AppHomeState();
}

class _AppHomeState extends State<_AppHome> {
  final NativeChannel _channel = NativeChannel();
  late final CaptureSession _session = CaptureSession(_channel);
  late final CaptureController _capture = CaptureController(
    targetSource: CaptureTargetSource(_channel),
    session: _session,
  );
  late final ScreenTranslationApi? _api = _createApi();
  late final TranslationController _translation = TranslationController(
    readFrame: _session.readFrame,
    translate: _api?.translate ?? _translateWithoutServer,
    deleteSession: _api?.deleteSession ?? (_) async {},
  );
  late final SettingsStore _settingsStore = SettingsStore(widget.dataDirectory);
  late final HistoryController _history = HistoryController(
    widget.dataDirectory,
  );
  late AppSettings _settings = widget.initialSettings;
  List<TranslatedItem>? _recordedItems;
  late final CaptionController _captions = CaptionController(
    audio: SystemAudioSource(_channel),
    connect: _connectAudioStream,
  );
  bool _hasScreenConsent = false;
  bool _hasAudioConsent = false;
  Caption? _recordedCaption;

  ScreenTranslationApi? _createApi() {
    final baseUrl = widget.config.apiBaseUrl;
    return baseUrl == null ? null : ScreenTranslationApi(baseUrl: baseUrl);
  }

  Future<AudioConnection> _connectAudioStream(TargetLanguage target) async {
    final baseUrl = widget.config.apiBaseUrl;
    if (baseUrl == null) {
      throw _serverNotConfigured;
    }
    return AudioStreamApi(baseUrl: baseUrl).connect(target);
  }

  @override
  void initState() {
    super.initState();
    _translation.addListener(_recordHistory);
    _captions.addListener(_recordCaption);
    unawaited(_history.load());
  }

  @override
  void dispose() {
    _translation.dispose();
    _captions.dispose();
    _capture.dispose();
    _history.dispose();
    _api?.close();
    super.dispose();
  }

  void _updateSettings(AppSettings settings) {
    setState(() => _settings = settings);
    unawaited(_settingsStore.save(settings));
  }

  /// 동의한 경우에만 새로 나온 번역을 남긴다. (SET-10)
  void _recordHistory() {
    final items = _translation.result?.items;
    if (!_settings.saveHistory ||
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
    if (!_settings.saveHistory ||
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

  Future<void> _start() async {
    final mode = _settings.mode;
    final needsConsent =
        (mode.usesScreen && !_hasScreenConsent) ||
        (mode.usesAudio && !_hasAudioConsent);
    if (needsConsent) {
      final agreed = await askCaptureConsent(context, mode);
      if (!agreed || !mounted) {
        return;
      }
      _hasScreenConsent = _hasScreenConsent || mode.usesScreen;
      _hasAudioConsent = _hasAudioConsent || mode.usesAudio;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (context) => mode == TranslationMode.audio
            ? CaptionScreen(captions: _captions)
            : CaptureScreen(
                capture: _capture,
                translation: _translation,
                options: TranslationOptions(source: _settings.source),
                captions: mode.usesAudio ? _captions : null,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return HomeScreen(
      settings: _settings,
      onSettingsChanged: _updateSettings,
      onOpenHistory: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (context) => HistoryScreen(history: _history),
        ),
      ),
      onStart: _start,
      onOpenOverlayPoc: widget.config.environment == AppEnvironment.development
          ? () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (context) => const OverlayPocScreen(),
              ),
            )
          : null,
    );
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
