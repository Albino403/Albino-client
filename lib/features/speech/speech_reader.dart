import 'dart:async';

import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:flutter/foundation.dart';

enum SpeechPhase { off, waiting, speaking, paused, error }

/// Reads translated sentences aloud, one at a time.
///
/// Sentences are kept only in memory and never logged.
final class SpeechReader extends ChangeNotifier {
  SpeechReader({NativeChannel? channel})
    : _channel = channel ?? NativeChannel();

  /// Keeps reading while the user moves between screens.
  static final shared = SpeechReader();

  static const voiceMissing = 'speech_voice_missing';
  static const _pollInterval = Duration(milliseconds: 200);

  /// Text recognition can lose a sentence for a moment. It counts as gone, and
  /// is read again when it returns, only after this many frames without it.
  static const _framesUntilGone = 3;

  final NativeChannel _channel;

  /// Sentences on screen and the number of latest frames that missed them.
  final Map<String, int> _visible = {};
  final List<String> _pending = [];
  SpeechPhase _phase = SpeechPhase.off;
  String? _current;
  String? _errorCode;
  Timer? _poll;
  int _run = 0;

  SpeechPhase get phase => _phase;

  /// The sentence being read, or null when nothing is read.
  String? get current => _current;
  String? get errorCode => _errorCode;

  bool get _active =>
      _phase == SpeechPhase.waiting || _phase == SpeechPhase.speaking;

  /// Turns reading on, or resumes it with what is on screen now.
  void start() {
    if (_active) return;
    _errorCode = null;
    _pending
      ..clear()
      ..addAll(_visible.keys);
    _phase = SpeechPhase.waiting;
    notifyListeners();
    unawaited(_readNext());
  }

  Future<void> pause() => _silence(SpeechPhase.paused);

  Future<void> stop() => _silence(SpeechPhase.off);

  /// Takes every translated sentence of the latest frame, in reading order.
  /// Only new ones are read; waiting ones that left the screen are dropped.
  void showSentences(Iterable<String> sentences) {
    final shown = {
      for (final sentence in sentences)
        if (sentence.trim() case final text when text.isNotEmpty) text,
    };
    _visible.updateAll((text, missed) => shown.contains(text) ? 0 : missed + 1);
    _visible.removeWhere((_, missed) => missed >= _framesUntilGone);
    _pending.removeWhere((text) => !_visible.containsKey(text));
    for (final text in shown) {
      if (_visible.containsKey(text)) continue;
      _visible[text] = 0;
      if (_active) _pending.add(text);
    }
    if (_phase == SpeechPhase.waiting) unawaited(_readNext());
  }

  /// Forgets the screen and silences its sentences, but keeps reading turned
  /// on for the next translation.
  void clear() {
    _visible.clear();
    _pending.clear();
    if (_phase != SpeechPhase.speaking) return;
    unawaited(_silence(SpeechPhase.waiting));
  }

  /// Reads [text] once so that the user can check the voice.
  void preview(String text) {
    if (_phase != SpeechPhase.waiting) return;
    _pending.insert(0, text);
    unawaited(_readNext());
  }

  Future<void> _silence(SpeechPhase phase) async {
    _run++;
    _poll?.cancel();
    _pending.clear();
    _current = null;
    _errorCode = null;
    _phase = phase;
    notifyListeners();
    try {
      await _channel.invoke<void>('speech.stop');
    } on NativePlatformException {
      // Nothing can be playing when the native side is unavailable.
    }
  }

  Future<void> _readNext() async {
    if (_pending.isEmpty) {
      if (_phase == SpeechPhase.speaking) {
        _phase = SpeechPhase.waiting;
        _current = null;
        notifyListeners();
      }
      return;
    }
    final run = ++_run;
    final text = _current = _pending.removeAt(0);
    _phase = SpeechPhase.speaking;
    notifyListeners();
    try {
      await _channel.invoke<void>('speech.speak', text);
    } on NativePlatformException catch (error) {
      _fail(run, error);
      return;
    }
    if (run == _run) _scheduleCheck(run);
  }

  void _scheduleCheck(int run) =>
      _poll = Timer(_pollInterval, () => unawaited(_checkFinished(run)));

  Future<void> _checkFinished(int run) async {
    bool speaking;
    try {
      speaking = await _channel.invoke<bool>('speech.isSpeaking') ?? false;
    } on NativePlatformException catch (error) {
      _fail(run, error);
      return;
    }
    if (run != _run) return;
    if (speaking) {
      _scheduleCheck(run);
    } else {
      await _readNext();
    }
  }

  void _fail(int run, NativePlatformException error) {
    if (run != _run) return;
    _run++;
    _pending.clear();
    _current = null;
    _errorCode = error.code;
    _phase = SpeechPhase.error;
    notifyListeners();
  }

  @override
  void dispose() {
    _run++;
    _poll?.cancel();
    super.dispose();
  }
}
