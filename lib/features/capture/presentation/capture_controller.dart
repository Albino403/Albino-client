import 'dart:async';

import 'package:albino_client/core/errors/app_exception.dart';
import 'package:albino_client/features/capture/data/capture_session.dart';
import 'package:albino_client/features/capture/data/capture_target_source.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/capture/domain/captured_frame.dart';
import 'package:flutter/foundation.dart';

/// 캡처 대상 선택과 미리보기를 관리한다.
final class CaptureController extends ChangeNotifier {
  CaptureController({
    required CaptureTargetSource targetSource,
    required CaptureSession session,
  }) : _targetSource = targetSource,
       _session = session;

  static const _previewInterval = Duration(milliseconds: 250);

  final CaptureTargetSource _targetSource;
  final CaptureSession _session;

  List<CaptureTarget> _targets = const [];
  CaptureTarget? _target;
  CapturedFrame? _preview;
  AppException? _error;
  Timer? _previewTimer;
  bool _isLoading = false;
  bool _isReading = false;
  bool _isDisposed = false;

  List<CaptureTarget> get targets => _targets;
  bool get isLoading => _isLoading;

  /// 캡처 중인 대상. 없으면 화면을 선택하는 단계다.
  CaptureTarget? get target => _target;

  /// 미리보기에 표시할 최신 전체 프레임.
  CapturedFrame? get preview => _preview;

  AppException? get error => _error;

  Future<void> loadTargets() async {
    if (_isLoading) {
      return;
    }
    _isLoading = true;
    _notify();
    try {
      _targets = await _targetSource.listTargets();
    } on AppException catch (error) {
      _targets = const [];
      _error = error;
    } finally {
      _isLoading = false;
      _notify();
    }
  }

  Future<void> select(CaptureTarget target) async {
    _error = null;
    try {
      await _session.start(target);
    } on AppException catch (error) {
      _error = error;
      _notify();
      // 목록을 만든 뒤 닫힌 창일 수 있으므로 다시 불러온다.
      await loadTargets();
      return;
    }
    if (_isDisposed) {
      return;
    }
    _target = target;
    _preview = null;
    resumePreview();
  }

  /// 번역 중에는 프레임을 두 번 읽지 않도록 미리보기를 멈춘다.
  void suspendPreview() {
    _previewTimer?.cancel();
    _previewTimer = null;
    _error = null;
    _notify();
  }

  void resumePreview({AppException? error}) {
    _error = error;
    _previewTimer?.cancel();
    _previewTimer = Timer.periodic(_previewInterval, (_) => _readPreview());
    _notify();
    unawaited(_readPreview());
  }

  /// 캡처를 끝내고 화면을 다시 선택하게 한다.
  Future<void> close({AppException? error}) async {
    _previewTimer?.cancel();
    _previewTimer = null;
    _target = null;
    _preview = null;
    _error = error;
    _notify();
    try {
      await _session.stop();
    } on AppException catch (error) {
      _error ??= error;
      _notify();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _previewTimer?.cancel();
    super.dispose();
  }

  Future<void> _readPreview() async {
    final timer = _previewTimer;
    if (_isReading || timer == null) {
      return;
    }
    _isReading = true;
    try {
      final frame = await _session.readFrame(
        afterFrameId: _preview?.frameId ?? 0,
      );
      if (frame != null && timer == _previewTimer) {
        _preview = frame;
        _notify();
      }
    } on AppException catch (error) {
      if (timer == _previewTimer) {
        await close(error: error);
        await loadTargets();
      }
    } finally {
      _isReading = false;
    }
  }

  void _notify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }
}
