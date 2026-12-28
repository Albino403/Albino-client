import 'dart:async';

import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:flutter/foundation.dart';

enum SpeechPhase { off, waiting, speaking, error }

enum SpeechSpeed {
  slow('느리게', -3),
  normal('보통', 0),
  fast('빠르게', 3),
  veryFast('아주 빠르게', 6);

  const SpeechSpeed(this.label, this.rate);

  final String label;

  /// Windows (SAPI) rate from -10 to 10. macOS converts it to its own speed.
  final int rate;
}

/// Reads translated sentences aloud, one at a time.
///
/// Sentences are kept only in memory and never logged.
final class SpeechReader extends ChangeNotifier {
  SpeechReader({
    NativeChannel? channel,
    this.modelFolder = const String.fromEnvironment('SPEECH_MODEL_DIR'),
  }) : _channel = channel ?? NativeChannel();

  /// Keeps reading while the user moves between screens.
  static final shared = SpeechReader();

  static const voiceMissing = 'speech_voice_missing';
  static const _pollInterval = Duration(milliseconds: 200);

  /// Text recognition can lose a sentence for a moment. It counts as gone, and
  /// is read again when it returns, only after this many frames without it.
  static const _framesUntilGone = 3;

  final NativeChannel _channel;

  /// Folder of the natural voice model. The system reads with its own voice when
  /// this is empty or the model does not work.
  final String modelFolder;

  /// Sentences on screen and the number of latest frames that missed them.
  final Map<String, int> _visible = {};
  final List<String> _pending = [];
  SpeechPhase _phase = SpeechPhase.off;
  bool _isOn = false;
  SpeechSpeed _speed = SpeechSpeed.normal;
  String? _current;
  String? _errorCode;
  Timer? _poll;
  int _run = 0;

  /// The sentence whose speech is being created before its turn.
  String? _prepared;

  SpeechPhase get phase => _phase;

  /// Whether translations are read. A preview can play while this is false.
  bool get isOn => _isOn;

  SpeechSpeed get speed => _speed;

  /// Applies from the next sentence on.
  set speed(SpeechSpeed value) {
    if (_speed == value) return;
    _speed = value;
    notifyListeners();
  }

  /// The sentence being read, or null when nothing is read.
  String? get current => _current;
  String? get errorCode => _errorCode;

  SpeechPhase get _resting => _isOn ? SpeechPhase.waiting : SpeechPhase.off;

  /// Turns reading on with what is on screen now, or retries after an error.
  void start() {
    if (_isOn && _phase != SpeechPhase.error) return;
    _isOn = true;
    _errorCode = null;
    _pending
      ..clear()
      ..addAll(_visible.keys);
    _phase = SpeechPhase.waiting;
    notifyListeners();
    _loadModel();
    unawaited(_readNext());
  }

  Future<void> stop() async {
    _isOn = false;
    await _silence();
    _releaseModel();
  }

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
      if (_isOn && _phase != SpeechPhase.error) _pending.add(text);
    }
    if (_phase == SpeechPhase.waiting) {
      unawaited(_readNext());
    } else {
      _prepareNext();
    }
  }

  /// Forgets the screen and silences its sentences, but keeps reading turned
  /// on for the next translation.
  void clear() {
    _visible.clear();
    _pending.clear();
    if (_phase != SpeechPhase.speaking) return;
    // This may have ended a preview while reading is off.
    unawaited(_silence().then((_) => _releaseModel()));
  }

  /// Reads [text] at once so that the user can check the voice, even while
  /// reading is off.
  void preview(String text) {
    _poll?.cancel();
    _errorCode = null;
    _pending.insert(0, text);
    _loadModel();
    unawaited(_readNext());
  }

  void _loadModel() => _tellModel('speech.load', {'modelFolder': modelFolder});

  /// The model takes much memory, so it is kept only while reading is on.
  void _releaseModel() {
    // A new preview may have started while the old speech was being stopped.
    if (!_isOn && _phase != SpeechPhase.speaking) _tellModel('speech.release');
  }

  /// Creates the next speech during the current one, so that no pause is heard
  /// between them.
  void _prepareNext() {
    if (_phase != SpeechPhase.speaking || _pending.isEmpty) return;
    final text = _pending.first;
    if (_prepared == text) return;
    _prepared = text;
    _tellModel('speech.prepare', {'text': text, 'rate': _speed.rate});
  }

  void _tellModel(String method, [Map<String, Object>? arguments]) {
    if (modelFolder.isEmpty) return;
    unawaited(
      _channel
          .invoke<void>(method, arguments)
          // Reading itself reports what the user has to know.
          .catchError(
            (_) {},
            test: (error) => error is NativePlatformException,
          ),
    );
  }

  Future<void> _silence() async {
    _run++;
    _poll?.cancel();
    _pending.clear();
    _current = null;
    _errorCode = null;
    _phase = _resting;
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
        _phase = _resting;
        _current = null;
        notifyListeners();
        _releaseModel();
      }
      return;
    }
    final run = ++_run;
    final text = _current = _pending.removeAt(0);
    _prepared = null;
    _phase = SpeechPhase.speaking;
    notifyListeners();
    try {
      await _channel.invoke<void>('speech.speak', {
        'text': text,
        'rate': _speed.rate,
      });
    } on NativePlatformException catch (error) {
      _fail(run, error);
      return;
    }
    if (run != _run) return;
    _scheduleCheck(run);
    _prepareNext();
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
    _releaseModel();
  }

  @override
  void dispose() {
    _run++;
    _poll?.cancel();
    super.dispose();
  }
}
