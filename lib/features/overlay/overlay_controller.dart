import 'dart:async';

import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/overlay/overlay_frame_sender.dart';
import 'package:albino_client/features/overlay/translation_frame.dart';
import 'package:flutter/foundation.dart';

/// Single-owner PoC controls. NativeChannel owns native error conversion.
final class OverlayController extends ChangeNotifier {
  OverlayController({NativeChannel? channel, this.onTargetClosed})
    : _channel = channel ?? NativeChannel();

  final NativeChannel _channel;
  final Future<void> Function()? onTargetClosed;
  bool busy = false;
  String status = '오버레이 대기';
  OverlaySnapshot? snapshot;
  Timer? _timer;
  bool _reading = false;
  int _mockId = 0;

  Future<void> sendMockFrame() async {
    if (busy || _disposed) return;
    busy = true;
    notifyListeners();
    try {
      final sender = OverlayFrameSender(channel: _channel);
      final accepted = await sender.send(mockTranslationFrame(_mockId++));
      status = accepted ? 'Mock 프레임 표시 요청 완료' : '오래된 프레임 무시';
    } on NativePlatformException catch (error) {
      status = '프레임 전송 실패: ${error.code}';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> clearFrame() async {
    if (busy || _disposed) return;
    busy = true;
    notifyListeners();
    try {
      await OverlayFrameSender(channel: _channel).clear();
      _mockId = 0;
      status = '프레임 초기화 완료';
    } on NativePlatformException catch (error) {
      status = '프레임 초기화 실패: ${error.code}';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> create() => _execute('create');
  Future<void> show() => _execute('show');
  Future<void> hide() => _execute('hide');
  Future<void> close() => _execute('close');

  Future<void> attach(String hwnd) => _execute('attach', hwnd.trim());

  Future<void> attachForeground() async {
    if (busy || _disposed) return;
    busy = true;
    status = '3초 안에 대상 창을 활성화하세요.';
    notifyListeners();
    await Future<void>.delayed(const Duration(seconds: 3));
    if (_disposed) return;
    busy = false;
    await _execute('attachForeground');
  }

  Future<void> start() => _execute('start');
  Future<void> stop() => _execute('stop');
  Future<void> detach() => _execute('detach');

  bool _disposed = false;

  Future<void> _execute(String action, [String? hwnd]) async {
    if (busy || _disposed) return;
    busy = true;
    notifyListeners();
    try {
      await _channel.invoke<void>('overlay.$action', hwnd);
      status = 'overlay.$action 완료';
      if (action == 'start') {
        _timer?.cancel();
        _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
          unawaited(_refresh());
        });
      } else if (action == 'stop' || action == 'close' || action == 'detach') {
        _timer?.cancel();
        _timer = null;
      }
      if (action == 'attach' ||
          action == 'attachForeground' ||
          action == 'start' ||
          action == 'stop' ||
          action == 'detach' ||
          (action == 'close' && snapshot != null)) {
        await _refresh();
      }
    } on NativePlatformException catch (error) {
      status = '오버레이 작업 실패: ${error.code}';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _refresh() async {
    if (_reading || _disposed) return;
    _reading = true;
    try {
      final data = await _channel.invoke<Object?>('overlay.getStatus');
      if (_disposed) return;
      final previous = snapshot?.state;
      snapshot = OverlaySnapshot.fromMap(data);
      if (snapshot?.tracking == false) {
        _timer?.cancel();
        _timer = null;
      }
      if (snapshot?.state == 'target_closed' && previous != 'target_closed') {
        final callback = onTargetClosed;
        if (callback != null) unawaited(callback());
      }
      notifyListeners();
    } on NativePlatformException catch (error) {
      if (!_disposed) {
        status = '상태 조회 실패: ${error.code}';
        _timer?.cancel();
        _timer = null;
        notifyListeners();
      }
    } on FormatException {
      if (!_disposed) {
        status = '잘못된 오버레이 상태 응답';
        _timer?.cancel();
        _timer = null;
        notifyListeners();
      }
    } finally {
      _reading = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

final class OverlaySnapshot {
  const OverlaySnapshot(
    this.state,
    this.tracking,
    this.visible,
    this.x,
    this.y,
    this.width,
    this.height,
    this.dpi,
  );

  final String state;
  final bool tracking;
  final bool visible;
  final int x, y, width, height, dpi;

  factory OverlaySnapshot.fromMap(Object? value) {
    if (value is! Map<Object?, Object?> ||
        value['state'] is! String ||
        value['tracking'] is! bool ||
        value['visible'] is! bool ||
        value['x'] is! int ||
        value['y'] is! int ||
        value['width'] is! int ||
        value['height'] is! int ||
        value['dpi'] is! int) {
      throw const FormatException('Invalid overlay status');
    }
    return OverlaySnapshot(
      value['state']! as String,
      value['tracking']! as bool,
      value['visible']! as bool,
      value['x']! as int,
      value['y']! as int,
      value['width']! as int,
      value['height']! as int,
      value['dpi']! as int,
    );
  }
}
