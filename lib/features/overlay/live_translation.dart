import 'dart:async';

import 'package:albino_client/core/errors/app_exception.dart';
import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/capture/data/capture_session.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/overlay/translation_frame.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/overlay/unsupported_screen.dart';
import 'package:albino_client/features/speech/speech_reader.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:albino_client/features/translation/domain/translation_result.dart';
import 'package:albino_client/features/translation/presentation/translation_controller.dart';
import 'package:flutter/foundation.dart';

/// The native renderer rejects a whole frame with more items than this.
const _maxItems = 256;

const _targetCheckInterval = Duration(milliseconds: 500);

/// Boxes already use the full captured client area, so nothing is rescaled.
TranslationFrame overlayFrameFrom(int id, TranslationResult result) =>
    TranslationFrame(
      id,
      result.captureInfo.frameWidth,
      result.captureInfo.frameHeight,
      result.items
          .take(_maxItems)
          .map(
            (item) => TranslationItem(
              item.text,
              item.translatedText,
              PixelBox(
                item.box.x.toDouble(),
                item.box.y.toDouble(),
                item.box.width.toDouble(),
                item.box.height.toDouble(),
              ),
              item.confidence,
              tilt: item.tilt,
            ),
          ),
    );

/// Runs capture and translation for one window and shows the results over it.
///
/// Pause, resume and stop go through [TranslationSession]; its commands drive
/// the translator. The owner disposes this before the objects passed in.
final class LiveTranslation {
  LiveTranslation({
    required TranslationSession session,
    required TranslationController translation,
    required CaptureSession capture,
    NativeChannel? channel,
    SpeechReader? speech,
  }) : _session = session,
       _translation = translation,
       _capture = capture,
       _channel = channel ?? NativeChannel(),
       _speech = speech ?? SpeechReader.shared {
    _commands = _session.commands.listen(_onCommand);
    _translation.addListener(_onTranslation);
  }

  final TranslationSession _session;
  final TranslationController _translation;
  final CaptureSession _capture;
  final NativeChannel _channel;
  final SpeechReader _speech;
  late final StreamSubscription<TranslationCommand> _commands;
  ({ScreenRect? region, TranslationOptions options})? _request;
  TranslationResult? _shown;
  Timer? _targetCheck;
  int _displayId = 0;
  bool _disposed = false;

  /// Why capture or translation ended the last session.
  AppException? get error => _error;
  AppException? _error;

  /// Whether the target of the active session is minimized. A minimized window
  /// sends no frames and its overlay stays hidden until it is restored.
  ValueListenable<bool> get minimized => _minimized;
  final _minimized = ValueNotifier(false);

  /// Why the active session may show nothing, or null when it can.
  ValueListenable<UnsupportedScreen?> get unsupported => _unsupported;
  final _unsupported = ValueNotifier<UnsupportedScreen?>(null);
  bool _exclusiveFullscreen = false;

  /// Failures are reported by [TranslationSession.errorCode]. Does nothing
  /// while a session is active.
  Future<void> start(
    CaptureTarget target, {
    ScreenRect? region,
    TranslationOptions options = const TranslationOptions(),
  }) => _session.start(
    useMock: false,
    prepare: () async {
      _error = null;
      try {
        if (target.kind != CaptureTargetKind.window) {
          throw const NativePlatformException(
            code: 'unsupported_target',
            message: 'The overlay can only follow a window.',
          );
        }
        await _capture.start(target);
        await _channel.invoke<void>('overlay.attach', '${target.handle}');
        await _channel.invoke<void>('overlay.start');
      } on NativePlatformException {
        _release();
        rethrow;
      }
      if (_disposed) return _release();
      _request = (region: region, options: options);
    },
  );

  void _onCommand(TranslationCommand command) {
    switch (command) {
      case TranslationCommand.start:
        final request = _request;
        if (request == null) return;
        _translation.start(region: request.region, options: request.options);
        _watchTarget();
      case TranslationCommand.pause:
        _translation.pause();
        _speech.clear();
      case TranslationCommand.resume:
        _translation.resume();
      case TranslationCommand.stop:
        _translation.stop();
        _release();
    }
  }

  void _watchTarget() {
    _targetCheck?.cancel();
    var checking = false;
    _targetCheck = Timer.periodic(_targetCheckInterval, (timer) async {
      if (checking) return;
      checking = true;
      try {
        final status = await _channel.invoke<Object?>('overlay.getStatus');
        // The session may have ended while the status was read.
        if (!timer.isActive) return;
        _minimized.value = status is Map && status['minimized'] == true;
        _exclusiveFullscreen =
            status is Map && status['exclusiveFullscreen'] == true;
        _updateUnsupported();
      } on NativePlatformException {
        // Only the notice depends on this; capture reports real failures.
      } finally {
        checking = false;
      }
    });
  }

  void _updateUnsupported() => _unsupported.value = _exclusiveFullscreen
      ? UnsupportedScreen.exclusiveFullscreen
      : _translation.blackScreen
      ? UnsupportedScreen.black
      : null;

  void _onTranslation() {
    _updateUnsupported();
    if (_translation.error case final error?) {
      _error = error;
      unawaited(_session.fail(error.code));
      return;
    }
    final result = _translation.result;
    if (result == null || identical(result, _shown)) return;
    _shown = result;
    _speech.showSentences(result.items.map((item) => item.translatedText));
    // A still screen keeps its capture frame ID when it is translated again,
    // and the overlay ignores repeated IDs.
    unawaited(_session.acceptFrame(overlayFrameFrom(_displayId++, result)));
  }

  /// Both calls are sent at once so they cannot land after a later start.
  void _release() {
    _request = null;
    _shown = null;
    _targetCheck?.cancel();
    _targetCheck = null;
    _minimized.value = false;
    _exclusiveFullscreen = false;
    _unsupported.value = null;
    _speech.clear();
    unawaited(_ignoreFailure(_capture.stop()));
    unawaited(_ignoreFailure(_channel.invoke<void>('overlay.detach')));
  }

  Future<void> _ignoreFailure(Future<void> call) async {
    try {
      await call;
    } on NativePlatformException {
      // The native side also releases both at application shutdown.
    }
  }

  void dispose() {
    _disposed = true;
    unawaited(_commands.cancel());
    _translation.removeListener(_onTranslation);
    _translation.stop();
    _release();
    _minimized.dispose();
    _unsupported.dispose();
  }
}
