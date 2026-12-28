import 'dart:async';
import 'dart:math';

import 'package:albino_client/core/errors/app_exception.dart';
import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/capture/domain/captured_frame.dart';
import 'package:albino_client/features/translation/domain/screen_translation.dart';
import 'package:albino_client/features/translation/domain/translation_cache.dart';
import 'package:albino_client/features/translation/domain/translation_options.dart';
import 'package:albino_client/features/translation/domain/translation_result.dart';
import 'package:flutter/foundation.dart';

typedef ReadFrame =
    Future<CapturedFrame?> Function({int afterFrameId, ScreenRect? region});

typedef TranslateFrame =
    Future<ScreenTranslation> Function({
      required String frameId,
      required String sessionId,
      required Uint8List jpegBytes,
      required TranslationOptions options,
    });

typedef DeleteSession = Future<void> Function(String sessionId);

enum TranslationStatus { idle, running, paused, failed }

/// 캡처한 화면을 번역해 최신 결과를 제공한다.
///
/// 요청은 한 번에 하나만 보내므로 응답 순서가 뒤바뀌지 않는다. 일시정지나 종료
/// 이후에 도착한 응답은 [_generation]으로 구분해 버린다.
final class TranslationController extends ChangeNotifier {
  TranslationController({
    required ReadFrame readFrame,
    required TranslateFrame translate,
    required DeleteSession deleteSession,
    this.interval = const Duration(milliseconds: 700),
  }) : _readFrame = readFrame,
       _translate = translate,
       _deleteSession = deleteSession;

  static const _maxRetries = 3;
  static const _firstRetryDelay = Duration(milliseconds: 500);

  /// 번역하지 못한 문장이 있으면 약 2초, 4초, 8초 뒤에 같은 화면을 다시 보낸다.
  static const _firstRetryPolls = 3;

  /// 장면 전환처럼 잠깐 검은 화면은 알리지 않는다.
  static const _blackScreenDelay = Duration(seconds: 5);

  final ReadFrame _readFrame;
  final TranslateFrame _translate;
  final DeleteSession _deleteSession;

  /// 서버 제한(분당 120회)을 넘지 않도록 0.5초보다 길게 둔다.
  final Duration interval;

  final TranslationCache _cache = TranslationCache();
  final Stopwatch _clock = Stopwatch()..start();

  TranslationStatus _status = TranslationStatus.idle;
  TranslationResult? _result;
  AppException? _error;
  TranslationOptions _options = const TranslationOptions();
  ScreenRect? _region;
  String? _sessionId;
  Future<void> _loop = Future.value();
  Timer? _waitTimer;
  Timer? _blackTimer;
  bool _blackScreen = false;
  Completer<void>? _waiting;
  Uint8List? _shownImage;
  Uint8List? _incompleteImage;
  int _incompleteAttempts = 0;
  int _pollsUntilRetry = 0;
  int _generation = 0;
  int _lastFrameId = 0;
  int _retries = 0;
  int _translatedCount = 0;
  int _reusedCount = 0;
  int _latencySamples = 0;
  Duration _latencyTotal = Duration.zero;

  TranslationStatus get status => _status;

  /// 화면에 표시할 결과. 표시할 것이 없으면 null이다.
  TranslationResult? get result => _result;

  /// [TranslationStatus.failed]일 때의 원인.
  AppException? get error => _error;

  /// 서버 요청이 실패해 다시 보내는 중인지 여부. 다음 요청이 성공하면 풀린다.
  bool get retrying => _status == TranslationStatus.running && _retries > 0;

  /// 번역하는 동안 검은 화면만 계속 캡처되는지 여부.
  bool get blackScreen => _blackScreen;

  int get translatedCount => _translatedCount;

  /// 앱이나 서버가 저장해 둔 번역을 다시 쓴 문장 수.
  int get reusedCount => _reusedCount;

  /// 프레임을 읽기 시작해 결과를 내보내기까지 걸린 평균 시간.
  Duration? get averageLatency =>
      _latencySamples == 0 ? null : _latencyTotal ~/ _latencySamples;

  /// [region]은 전체 프레임 기준이며, 생략하면 화면 전체를 번역한다.
  void start({
    ScreenRect? region,
    TranslationOptions options = const TranslationOptions(),
  }) {
    stop();
    _region = region;
    _options = options;
    _sessionId = _createSessionId();
    _translatedCount = 0;
    _reusedCount = 0;
    _latencySamples = 0;
    _latencyTotal = Duration.zero;
    _run();
  }

  /// 새 요청을 멈춘다. 이미 표시한 번역은 그대로 둔다.
  void pause() {
    if (_status != TranslationStatus.running) {
      return;
    }
    _cancelRun();
    _status = TranslationStatus.paused;
    notifyListeners();
  }

  /// 일시정지했거나 실패한 번역을 현재 화면부터 다시 시작한다.
  void resume() {
    if (_status != TranslationStatus.paused &&
        _status != TranslationStatus.failed) {
      return;
    }
    _run();
  }

  /// 번역을 끝내고 표시 중인 결과와 저장한 화면을 지운다.
  void stop() {
    if (_status == TranslationStatus.idle) {
      return;
    }
    _cancelRun();
    _status = TranslationStatus.idle;
    _result = null;
    _error = null;
    _shownImage = null;
    _incompleteImage = null;
    _cache.clear();
    final sessionId = _sessionId!;
    _sessionId = null;
    // 진행 중인 요청이 서버 세션을 다시 만들지 않도록 끝난 뒤에 지운다.
    unawaited(_loop.whenComplete(() => _forgetSession(sessionId)));
    notifyListeners();
  }

  @override
  void dispose() {
    _cancelRun();
    _cache.clear();
    super.dispose();
  }

  void _run() {
    _cancelRun();
    _status = TranslationStatus.running;
    _error = null;
    _retries = 0;
    _lastFrameId = 0;
    _incompleteImage = null;
    _pollsUntilRetry = 0;
    _loop = _translateUntilCancelled(_generation);
    notifyListeners();
  }

  void _cancelRun() {
    _generation++;
    _clearBlackScreen();
    _waitTimer?.cancel();
    _waitTimer = null;
    _waiting?.complete();
    _waiting = null;
  }

  Future<void> _translateUntilCancelled(int generation) async {
    while (generation == _generation) {
      final startedAt = _clock.elapsed;
      Duration delay;
      try {
        await _translateLatestFrame(generation, startedAt);
        if (generation != _generation) {
          return;
        }
        if (_retries > 0) {
          _retries = 0;
          notifyListeners();
        }
        delay = interval - (_clock.elapsed - startedAt);
      } on AppException catch (error) {
        if (generation != _generation) {
          return;
        }
        if (error is! ApiException ||
            !error.isRetryable ||
            _retries >= _maxRetries) {
          _fail(error);
          return;
        }
        delay = error.retryAfter ?? _firstRetryDelay * (1 << _retries);
        _retries++;
        // 화면이 멈춰 있어도 같은 프레임을 다시 읽어 보낸다.
        _lastFrameId = 0;
        notifyListeners();
      }
      if (generation != _generation) {
        return;
      }
      await _wait(delay);
    }
  }

  Future<void> _translateLatestFrame(int generation, Duration startedAt) async {
    if (_pollsUntilRetry > 0 && --_pollsUntilRetry == 0) {
      // 멈춘 화면도 다시 읽어 서버에 보내도록 한다.
      _lastFrameId = 0;
      _shownImage = null;
    }
    final frame = await _readFrame(afterFrameId: _lastFrameId, region: _region);
    if (frame == null || generation != _generation) {
      return;
    }

    final image = frame.imageBytes;
    if (frame.black) {
      _publishBlackScreen(frame);
      return;
    }
    _clearBlackScreen();

    final shown = _result;
    if (shown != null && listEquals(image, _shownImage)) {
      // 번역 영역 밖만 바뀌었거나 창이 움직였다.
      _publish(frame, shown.forFrame(frame));
      return;
    }

    final cached = _cache.find(image);
    if (cached != null) {
      _reusedCount += cached.items.length;
      _publish(frame, cached.forFrame(frame));
      return;
    }

    final translation = await _translate(
      frameId: 'f-${frame.frameId}',
      sessionId: _sessionId!,
      jpegBytes: image,
      options: _options,
    );
    if (generation != _generation) {
      return;
    }
    if (translation.frameId != 'f-${frame.frameId}') {
      throw const ApiException(
        code: ApiErrorCode.invalidResponse,
        message: 'The server answered for a different frame.',
      );
    }

    final result = TranslationResult.fromTranslation(frame, translation);
    _scheduleIncompleteRetry(
      image,
      failed: translation.blocks.any((block) => block.failed),
    );
    if (result.items.length == translation.blocks.length) {
      _cache.store(image, result.withoutGray());
    }
    _translatedCount += result.items.length;
    _reusedCount += translation.blocks.where((block) => block.cached).length;
    _latencySamples++;
    _latencyTotal += _clock.elapsed - startedAt;
    _publish(frame, result);
  }

  /// 읽을 글자가 없으므로 서버에 보내지 않고 이전 번역만 지운다.
  void _publishBlackScreen(CapturedFrame frame) {
    _blackTimer ??= Timer(_blackScreenDelay, () {
      _blackScreen = true;
      notifyListeners();
    });
    _scheduleIncompleteRetry(frame.imageBytes, failed: false);
    _publish(
      frame,
      TranslationResult(
        frameId: frame.frameId,
        items: const [],
        captureInfo: CaptureInfo.fromFrame(frame),
      ),
    );
  }

  void _clearBlackScreen() {
    _blackTimer?.cancel();
    _blackTimer = null;
    _blackScreen = false;
  }

  void _scheduleIncompleteRetry(Uint8List image, {required bool failed}) {
    if (!failed) {
      _incompleteImage = null;
      _pollsUntilRetry = 0;
      return;
    }
    _incompleteAttempts = listEquals(image, _incompleteImage)
        ? _incompleteAttempts + 1
        : 1;
    _incompleteImage = image;
    _pollsUntilRetry = _incompleteAttempts > _maxRetries
        ? 0
        : _firstRetryPolls << (_incompleteAttempts - 1);
  }

  void _publish(CapturedFrame frame, TranslationResult result) {
    _lastFrameId = frame.frameId;
    _shownImage = frame.imageBytes;
    _result = result;
    notifyListeners();
  }

  void _fail(AppException error) {
    _cancelRun();
    _status = TranslationStatus.failed;
    _error = error;
    // 오래된 번역이 남지 않도록 원본 화면을 보여준다.
    _result = null;
    _shownImage = null;
    notifyListeners();
  }

  Future<void> _wait(Duration duration) {
    if (duration <= Duration.zero) {
      return Future.value();
    }
    final waiting = _waiting = Completer<void>();
    _waitTimer = Timer(duration, () {
      _waiting = null;
      waiting.complete();
    });
    return waiting.future;
  }

  Future<void> _forgetSession(String sessionId) async {
    try {
      await _deleteSession(sessionId);
    } on ApiException {
      // 서버가 일정 시간 뒤에 스스로 지우므로 사용자에게 알리지 않는다.
    }
  }

  static String _createSessionId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}
