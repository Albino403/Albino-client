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
  int _mockId = 0;

  Future<void> _run(Future<void> Function() action) async {
    if (busy || _disposed) return;
    busy = true;
    notifyListeners();
    try {
      await action();
      errorCode = null;
    } on NativePlatformException catch (error) {
      errorCode = error.code;
      state = TranslationState.error;
      try {
        await _channel.invoke<void>('overlay.hide');
      } on NativePlatformException {
        // The overlay may not have been created.
      }
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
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

  Future<void> start({bool useMock = true}) async {
    if (_active) return;
    await _run(() async {
      await _channel.invoke<void>('overlay.create');
      await OverlayFrameSender(channel: _channel).clear();
      _sequence.reset();
      _mockId = 0;
      original = false;
      overlayVisible = true;
      if (useMock) await _send(mockTranslationFrame(_mockId++));
      await _applyVisibility();
      state = TranslationState.running;
      _emit(TranslationCommand.start);
    });
  }

  Future<void> pause() async {
    if (state != TranslationState.running) return;
    await _run(() async {
      state = TranslationState.paused;
      _emit(TranslationCommand.pause);
    });
  }

  Future<void> resume() async {
    if (state != TranslationState.paused) return;
    await _run(() async {
      state = TranslationState.running;
      _emit(TranslationCommand.resume);
    });
  }

  Future<void> stop() async {
    if (!_active && state != TranslationState.error) return;
    await _run(() async {
      await _channel.invoke<void>('overlay.hide');
      await OverlayFrameSender(channel: _channel).clear();
      _sequence.reset();
      state = TranslationState.stopped;
      _emit(TranslationCommand.stop);
    });
  }

  Future<void> toggleOriginal() async {
    if (!_active) return;
    await _run(() async {
      original = !original;
      await _applyVisibility();
    });
  }

  Future<void> setVisible(bool visible) async {
    if (!_active) return;
    await _run(() async {
      overlayVisible = visible;
      await _applyVisibility();
    });
  }

  Future<void> acceptFrame(TranslationFrame frame) async {
    if (state != TranslationState.running) return;
    await _run(() async {
      await _send(frame);
    });
  }

  Future<void> nextMockFrame() async {
    if (state != TranslationState.running) return;
    await acceptFrame(mockTranslationFrame(_mockId++));
  }

  void _emit(TranslationCommand command) {
    if (!_disposed) _commands.add(command);
  }

  Future<void> handleCommand(String command) async {
    switch (command) {
      case 'start':
        await start();
      case 'pauseToggle':
        if (state == TranslationState.paused) {
          await resume();
        } else {
          await pause();
        }
      case 'original':
        await toggleOriginal();
      case 'visibility':
        await setVisible(!overlayVisible);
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
