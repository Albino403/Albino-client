import 'dart:async';

import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/overlay/overlay_frame_sender.dart';
import 'package:albino_client/features/overlay/translation_frame.dart';
import 'package:flutter/foundation.dart';

enum TranslationState { idle, running, paused, stopped, error }

enum TranslationCommand { start, pause, resume, stop }

/// Controls only mock rendering. Capture and translation remain owned by A.
final class TranslationSession extends ChangeNotifier {
  TranslationSession({NativeChannel? channel})
    : _channel = channel ?? NativeChannel();

  final NativeChannel _channel;
  final FrameSequence _sequence = FrameSequence();
  final _commands = StreamController<TranslationCommand>.broadcast();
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
  Future<void> _tail = Future<void>.value();

  Future<void> _run(Future<void> Function() action, {bool dropIfBusy = false}) {
    if (_disposed || (dropIfBusy && _pending > 0)) return Future<void>.value();
    _pending++;
    busy = true;
    final operation = _tail.then((_) async {
      if (_disposed) return;
      try {
        await action();
        if (state != TranslationState.error) errorCode = null;
      } on NativePlatformException catch (error) {
        final wasActive = _active;
        errorCode = error.code;
        state = TranslationState.error;
        if (wasActive) _emit(TranslationCommand.stop);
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

  Future<void> start({bool useMock = true, bool showOverlay = true}) async {
    await _run(() async {
      if (_active) return;
      await _channel.invoke<void>('overlay.create');
      await OverlayFrameSender(channel: _channel).clear();
      _sequence.reset();
      _mockId = 0;
      original = false;
      overlayVisible = showOverlay;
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

  Future<void> acceptFrame(TranslationFrame frame) async {
    if (state != TranslationState.running || busy) return;
    await _run(() async {
      if (state != TranslationState.running) return;
      await _send(frame);
    }, dropIfBusy: true);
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
