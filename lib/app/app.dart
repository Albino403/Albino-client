import 'package:albino_client/app/home_screen.dart';
import 'package:albino_client/core/config/app_config.dart';
import 'package:albino_client/core/constants/app_constants.dart';
import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/theme/app_theme.dart';
import 'package:albino_client/features/capture/data/capture_session.dart';
import 'package:albino_client/features/capture/data/capture_target_source.dart';
import 'package:albino_client/features/capture/presentation/capture_consent_dialog.dart';
import 'package:albino_client/features/capture/presentation/capture_controller.dart';
import 'package:albino_client/features/capture/presentation/capture_screen.dart';
import 'package:albino_client/features/overlay/overlay_poc_screen.dart';
import 'package:albino_client/features/translation/data/screen_translation_api.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:albino_client/features/translation/presentation/translation_controller.dart';
import 'package:flutter/material.dart';

class AlbinoApp extends StatelessWidget {
  const AlbinoApp({required this.config, super.key});

  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: config.environment == AppEnvironment.production
          ? AppConstants.appName
          : '${AppConstants.appName} (Development)',
      theme: AppTheme.light(),
      home: _AppHome(config: config),
    );
  }
}

/// 캡처와 번역 객체를 앱이 실행되는 동안 소유한다.
class _AppHome extends StatefulWidget {
  const _AppHome({required this.config});

  final AppConfig config;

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
  TranslationOptions _options = const TranslationOptions();
  bool _hasConsent = false;

  ScreenTranslationApi? _createApi() {
    final baseUrl = widget.config.apiBaseUrl;
    return baseUrl == null ? null : ScreenTranslationApi(baseUrl: baseUrl);
  }

  @override
  void dispose() {
    _translation.dispose();
    _capture.dispose();
    _api?.close();
    super.dispose();
  }

  Future<void> _start() async {
    if (!_hasConsent) {
      final agreed = await askCaptureConsent(context);
      if (!agreed || !mounted) {
        return;
      }
      _hasConsent = true;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (context) => CaptureScreen(
          capture: _capture,
          translation: _translation,
          options: _options,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return HomeScreen(
      source: _options.source,
      onSourceChanged: (source) =>
          setState(() => _options = TranslationOptions(source: source)),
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
    }) => Future.error(
      const ApiException(
        code: ApiErrorCode.notConfigured,
        message: 'API_BASE_URL is not configured.',
      ),
    );
