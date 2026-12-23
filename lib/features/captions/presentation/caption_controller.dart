import 'dart:async';

import 'package:albino_client/core/errors/app_exception.dart';
import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/features/captions/data/audio_stream_api.dart';
import 'package:albino_client/features/captions/data/system_audio_source.dart';
import 'package:albino_client/features/captions/domain/caption.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:flutter/foundation.dart';

typedef ConnectAudioStream =
    Future<AudioConnection> Function(TargetLanguage target);

enum CaptionStatus { idle, running, paused, failed }

/// PC에서 재생되는 소리의 자막을 제공한다.
///
/// 화면 번역과 상태를 나누어 소리를 쓸 수 없어도 화면 번역은 계속된다. (ERR-06)
final class CaptionController extends ChangeNotifier {
  CaptionController({
    required SystemAudioSource audio,
    required ConnectAudioStream connect,
    this.readInterval = const Duration(milliseconds: 200),
    this.firstRetryDelay = const Duration(seconds: 1),
  }) : _audio = audio,
       _connect = connect;

  static const _maxRetries = 3;
  static const _maxCaptions = 20;

  final SystemAudioSource _audio;
  final ConnectAudioStream _connect;
  final Duration readInterval;
  final Duration firstRetryDelay;

  CaptionStatus _status = CaptionStatus.idle;
  AppException? _error;
  TargetLanguage _target = TargetLanguage.korean;
  List<Caption> _finals = const [];
  Caption? _partial;
  Future<void> _loop = Future.value();
  Timer? _waitTimer;
  Completer<void>? _waiting;
  int _generation = 0;
  int _retries = 0;

  CaptionStatus get status => _status;

  /// [CaptionStatus.failed]일 때의 원인.
  AppException? get error => _error;

  /// 끝난 문장. 오래된 것부터 들어 있다.
  List<Caption> get finals => _finals;

  /// 아직 말하고 있는 문장.
  Caption? get partial => _partial;

  void start({TargetLanguage target = TargetLanguage.korean}) {
    stop();
    _target = target;
    _run();
  }

  /// 소리 수집과 서버 연결을 끝낸다. 이미 받은 자막은 그대로 둔다.
  void pause() {
    if (_status != CaptionStatus.running) {
      return;
    }
    _cancelRun();
    _status = CaptionStatus.paused;
    _partial = null;
    notifyListeners();
  }

  void resume() {
    if (_status == CaptionStatus.paused || _status == CaptionStatus.failed) {
      _run();
    }
  }

  void stop() {
    if (_status == CaptionStatus.idle) {
      return;
    }
    _cancelRun();
    _status = CaptionStatus.idle;
    _error = null;
    _finals = const [];
    _partial = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _cancelRun();
    super.dispose();
  }

  void _run() {
    _cancelRun();
    _status = CaptionStatus.running;
    _error = null;
    _retries = 0;
    final generation = _generation;
    // 네이티브 소리 세션은 하나뿐이므로 이전 실행이 정리된 뒤에 시작한다.
    _loop = _loop.then((_) => _streamUntilCancelled(generation));
    notifyListeners();
  }

  void _cancelRun() {
    _generation++;
    _finishWaiting();
  }

  Future<void> _streamUntilCancelled(int generation) async {
    while (generation == _generation) {
      try {
        await _streamOnce(generation);
      } on AppException catch (error) {
        if (generation != _generation) {
          return;
        }
        final isRetryable = error is ApiException
            ? error.isRetryable
            : error.code == AudioErrorCode.deviceLost;
        if (!isRetryable || _retries >= _maxRetries) {
          _cancelRun();
          _status = CaptionStatus.failed;
          _error = error;
          _partial = null;
          notifyListeners();
          return;
        }
        await _wait(firstRetryDelay * (1 << _retries));
        _retries++;
      }
    }
  }

  /// 취소되면 정상적으로 끝나고, 연결이 끊기면 오류를 던진다.
  Future<void> _streamOnce(int generation) async {
    final connection = await _connect(_target);
    final disconnected = Completer<void>();
    // 취소된 뒤에 끊긴 연결은 기다리는 곳이 없다.
    disconnected.future.ignore();
    void disconnect([Object? error]) {
      if (!disconnected.isCompleted) {
        disconnected.completeError(
          error is AppException
              ? error
              : const ApiException(
                  code: ApiErrorCode.network,
                  message: 'The audio stream was closed.',
                ),
        );
      }
    }

    final subscription = connection.captions.listen(
      (caption) => _show(generation, caption),
      onError: disconnect,
      onDone: disconnect,
    );
    try {
      if (generation != _generation) {
        return;
      }
      await _audio.start();
      while (generation == _generation) {
        final pcm = await _audio.read();
        if (generation != _generation) {
          return;
        }
        if (pcm.isNotEmpty) {
          connection.send(pcm);
        }
        await Future.any([disconnected.future, _wait(readInterval)]);
      }
    } finally {
      unawaited(subscription.cancel());
      unawaited(connection.close());
      await _stopAudio();
    }
  }

  Future<void> _stopAudio() async {
    try {
      await _audio.stop();
    } on AppException {
      // 다음 시작이 이전 세션을 대신하므로 원래 오류를 가리지 않는다.
    }
  }

  void _show(int generation, Caption caption) {
    if (generation != _generation) {
      return;
    }
    _retries = 0;
    if (caption.isFinal) {
      final finals = [..._finals, caption];
      _finals = finals.length > _maxCaptions ? finals.sublist(1) : finals;
      _partial = null;
    } else {
      _partial = caption;
    }
    notifyListeners();
  }

  Future<void> _wait(Duration duration) {
    // 연결이 끊겨 남은 이전 타이머가 이번 대기를 끝내지 않게 한다.
    _finishWaiting();
    final waiting = _waiting = Completer<void>();
    _waitTimer = Timer(duration, _finishWaiting);
    return waiting.future;
  }

  void _finishWaiting() {
    _waitTimer?.cancel();
    _waitTimer = null;
    _waiting?.complete();
    _waiting = null;
  }
}
