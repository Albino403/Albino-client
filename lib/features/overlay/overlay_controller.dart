import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:flutter/foundation.dart';

/// Single-owner PoC controls. NativeChannel owns native error conversion.
final class OverlayController extends ChangeNotifier {
  OverlayController({NativeChannel? channel})
    : _channel = channel ?? NativeChannel();

  final NativeChannel _channel;
  bool busy = false;
  String status = '오버레이 대기';

  Future<void> create() => _execute('create');
  Future<void> show() => _execute('show');
  Future<void> hide() => _execute('hide');
  Future<void> close() => _execute('close');

  bool _disposed = false;

  Future<void> _execute(String action) async {
    if (busy || _disposed) return;
    busy = true;
    notifyListeners();
    try {
      await _channel.invoke<void>('overlay.$action');
      status = 'overlay.$action 완료';
    } on NativePlatformException catch (error) {
      status = '오버레이 작업 실패: ${error.code}';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
