import 'dart:async';

import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/overlay/overlay_frame_sender.dart';
import 'package:albino_client/features/overlay/translation_frame.dart';
import 'package:flutter/foundation.dart';

enum TranslationState { idle, running, paused, stopped, error }

enum TranslationCommand { start, pause, resume, stop }

/// Controls overlay rendering. Capture and translation follow [commands].
final class TranslationSession extends ChangeNotifier {
  TranslationSession({NativeChannel? channel})
    : _channel = channel ?? NativeChannel();

  final NativeChannel _channel;
  final FrameSequence _sequence = FrameSequence();
  // Synchronous so that a stop releases its resources before a queued start.
  final _commands = StreamController<TranslationCommand>.broadcast(sync: true);
  Stream<TranslationCommand> get commands => _commands.stream;
  TranslationState state = TranslationState.idle;
  bool original = false;
  bool overlayVisible = true;
  bool busy = false;
  String? errorCode;
  bool _disposed = false;
  bool _upstreamActive = false;
  int _mockId = 0;
  int _pending = 0;
  TranslationFrame? _nextFrame;
  Future<void> _tail = Future<void>.value();

  Future<void> _run(Future<void> Function() action) {
    if (_disposed) return Future<void>.value();
    _pending++;
    busy = true;
    final operation = _tail.then((_) async {
      if (_disposed) return;
      try {
        await action();
        if (state != TranslationState.error) errorCode = null;
      } on NativePlatformException catch (error) {
        errorCode = error.code;
        state = TranslationState.error;
        _emit(TranslationCommand.stop);
        try {
          await _channel.invoke<void>('overlay.hide');
        } on NativePlatformException {
          // The overlay may not have been created.
        }
      }
    });
    final settled = operation.whenComplete(() {
      _pending--;
      busy = _pending > 0;
      if (!_disposed) notifyListeners();
    });
    // A failed operation must not prevent later control commands from running.
    _tail = settled.catchError((Object _, StackTrace _) {});
    notifyListeners();
    return settled;
  }

  bool get _active =>
      state == TranslationState.running || state == TranslationState.paused;

  Future<void> _applyVisibility() async {
    await _channel.invoke<void>(
      overlayVisible && !original ? 'overlay.show' : 'overlay.hide',
    );
  }

  Future<void> _send(TranslationFrame frame) async {
    // Track only accepted frames so a failed send can be retried.
    if (!_sequence.canAccept(frame.id)) return;
    if (!await OverlayFrameSender(channel: _channel).send(frame)) return;
    _sequence.accept(frame.id);
  }

  /// [prepare] connects the target before anything is shown. When it throws,
  /// the session fails without a command; a later failure emits a stop.
  Future<void> start({
    bool useMock = true,
    bool showOverlay = true,
    Future<void> Function()? prepare,
  }) async {
    await _run(() async {
      if (_active) return;
      _nextFrame = null;
      await _channel.invoke<void>('overlay.create');
      await OverlayFrameSender(channel: _channel).clear();
      _sequence.reset();
      _mockId = 0;
      original = false;
      overlayVisible = showOverlay;
      if (prepare != null) {
        await prepare();
        if (_disposed) return;
        _upstreamActive = true;
      }
      if (useMock) await _send(mockTranslationFrame(_mockId++));
      await _applyVisibility();
      state = TranslationState.running;
      _emit(TranslationCommand.start);
    });
  }

  Future<void> pause() async {
    await _run(() async {
      if (state != TranslationState.running) return;
      state = TranslationState.paused;
      _emit(TranslationCommand.pause);
    });
  }

  Future<void> resume() async {
    await _run(() async {
      if (state != TranslationState.paused) return;
      state = TranslationState.running;
      _emit(TranslationCommand.resume);
    });
  }

  Future<void> stop() async {
    await _run(() async {
      if (!_active && state != TranslationState.error) return;
      try {
        await _channel.invoke<void>('overlay.hide');
      } on NativePlatformException catch (error) {
        if (error.code != 'overlay_not_created') rethrow;
      }
      await OverlayFrameSender(channel: _channel).clear();
      _sequence.reset();
      state = TranslationState.stopped;
      _emit(TranslationCommand.stop);
    });
  }

  /// Ends an active session because capture or translation failed.
  Future<void> fail(String code) async {
    await _run(() async {
      if (!_active) return;
      throw NativePlatformException(
        code: code,
        message: 'Capture or translation failed.',
      );
    });
  }

  Future<void> toggleOriginal() async {
    await _run(() async {
      if (!_active) return;
      original = !original;
      await _applyVisibility();
    });
  }

  Future<void> setVisible(bool visible) async {
    await _run(() async {
      if (!_active) return;
      overlayVisible = visible;
      await _applyVisibility();
    });
  }

  /// While another operation runs, only the latest frame is kept for later.
  Future<void> acceptFrame(TranslationFrame frame) async {
    if (state != TranslationState.running) return;
    final queued = _nextFrame != null;
    _nextFrame = frame;
    if (queued) return;
    await _run(() async {
      final next = _nextFrame;
      _nextFrame = null;
      if (next == null || state != TranslationState.running) return;
      await _send(next);
    });
  }

  Future<void> nextMockFrame() async {
    if (state != TranslationState.running) return;
    await acceptFrame(mockTranslationFrame(_mockId++));
  }

  void _emit(TranslationCommand command) {
    if (command == TranslationCommand.start) _upstreamActive = true;
    if (command == TranslationCommand.stop) {
      if (!_upstreamActive) return;
      _upstreamActive = false;
    }
    if (!_disposed) _commands.add(command);
  }

  Future<void> handleCommand(String command) async {
    switch (command) {
      case 'start':
        await start();
      case 'pauseToggle':
        await _run(() async {
          if (state == TranslationState.paused) {
            state = TranslationState.running;
            _emit(TranslationCommand.resume);
          } else if (state == TranslationState.running) {
            state = TranslationState.paused;
            _emit(TranslationCommand.pause);
          }
        });
      case 'original':
        await toggleOriginal();
      case 'visibility':
        await _run(() async {
          if (!_active) return;
          overlayVisible = !overlayVisible;
          await _applyVisibility();
        });
      case 'stop':
        await stop();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_commands.close());
    super.dispose();
  }
}
