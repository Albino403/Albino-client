import 'dart:async';

import 'package:albino_client/core/errors/app_exception.dart';
import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/capture/data/capture_session.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/capture/domain/captured_frame.dart';
import 'package:albino_client/features/overlay/text_tracker.dart';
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

/// Reading and comparing one image takes a fraction of this.
const _trackInterval = Duration(milliseconds: 120);

const _targetCheckInterval = Duration(milliseconds: 500);

/// Boxes already use the full captured client area, so nothing is rescaled.
/// [moves] holds how far every item scrolled, or null for a hidden one.
TranslationFrame overlayFrameFrom(
  int id,
  TranslationResult result, {
  List<TextMove?>? moves,
}) => TranslationFrame(
  id,
  result.captureInfo.frameWidth,
  result.captureInfo.frameHeight,
  [
    for (final (index, item) in result.items.take(_maxItems).indexed)
      if (moves == null ? _still : moves[index] case final move?)
        TranslationItem(
          item.text,
          item.translatedText,
          PixelBox(
            (item.box.x + move.x).toDouble(),
            (item.box.y + move.y).toDouble(),
            item.box.width.toDouble(),
            item.box.height.toDouble(),
          ),
          item.confidence,
          tilt: item.tilt?.shift(move.x, move.y),
        ),
  ],
);

const TextMove _still = (x: 0, y: 0);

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

  /// Follows the texts of [_shown] while the next translation is on its way.
  TextTracker? _tracker;
  List<TextMove?>? _moves;
  int _trackedFrameId = 0;
  Timer? _trackTimer;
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

  /// Whether a failed request of the active session is being sent again.
  ValueListenable<bool> get retrying => _retrying;
  final _retrying = ValueNotifier(false);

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
        await _capture.start(target);
        switch (target.kind) {
          case CaptureTargetKind.window:
            await _channel.invoke<void>('overlay.attach', '${target.handle}');
          case CaptureTargetKind.monitor:
            await _channel.invoke<void>('overlay.attachMonitor', target.handle);
        }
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
        _watchText();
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

  void _watchText() {
    _trackTimer?.cancel();
    var tracking = false;
    _trackTimer = Timer.periodic(_trackInterval, (_) async {
      if (tracking || _session.state != TranslationState.running) return;
      tracking = true;
      await _track();
      tracking = false;
    });
  }

  /// Moves the translations to where their texts are now. (OCR-07)
  Future<void> _track({bool show = false}) async {
    final result = _shown;
    final tracker = _tracker;
    if (result == null || tracker == null) return;
    GrayFrame? frame;
    try {
      frame = await _capture.readGray(
        afterFrameId: _trackedFrameId,
        region: _request?.region,
      );
    } on NativePlatformException {
      // The translation stays where it is; capture reports real failures.
    }
    // A newer result or the end of the session replaced the tracker.
    if (!identical(tracker, _tracker)) return;
    var changed = show;
    if (frame != null) {
      _trackedFrameId = frame.frameId;
      final moves = tracker.update(frame.image);
      if (!listEquals(moves, _moves)) {
        _moves = moves;
        changed = true;
      }
    }
    if (changed) _show(result);
  }

  void _updateUnsupported() => _unsupported.value = _exclusiveFullscreen
      ? UnsupportedScreen.exclusiveFullscreen
      : _translation.blackScreen
      ? UnsupportedScreen.black
      : null;

  void _onTranslation() {
    _updateUnsupported();
    _retrying.value = _translation.retrying;
    if (_translation.error case final error?) {
      _error = error;
      unawaited(_session.fail(error.code));
      return;
    }
    final result = _translation.result;
    if (result == null || identical(result, _shown)) return;
    _shown = result;
    // The voice only reads Korean.
    if (_request?.options.target == TargetLanguage.korean) {
      _speech.showSentences(result.items.map((item) => item.translatedText));
    }
    _moves = null;
    _tracker = _trackerFor(result);
    if (_tracker == null) {
      _show(result);
    } else {
      // The screen may have scrolled while the server was translating.
      _trackedFrameId = result.frameId;
      unawaited(_track(show: true));
    }
  }

  static TextTracker? _trackerFor(TranslationResult result) {
    final CaptureInfo(:gray, :region) = result.captureInfo;
    if (gray == null || region == null || result.items.isEmpty) return null;
    return TextTracker(gray, [
      for (final item in result.items.take(_maxItems))
        item.box.shift(-region.x, -region.y),
    ]);
  }

  /// A still screen keeps its capture frame ID when it is shown again, and the
  /// overlay ignores repeated IDs, so every call gets an own one.
  void _show(TranslationResult result) => unawaited(
    _session.acceptFrame(overlayFrameFrom(_displayId++, result, moves: _moves)),
  );

  /// Both calls are sent at once so they cannot land after a later start.
  void _release() {
    _request = null;
    _shown = null;
    _tracker = null;
    _moves = null;
    _trackTimer?.cancel();
    _trackTimer = null;
    _targetCheck?.cancel();
    _targetCheck = null;
    _minimized.value = false;
    _exclusiveFullscreen = false;
    _unsupported.value = null;
    _retrying.value = false;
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
    _retrying.dispose();
  }
}
