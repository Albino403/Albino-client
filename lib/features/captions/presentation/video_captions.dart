import 'dart:async';

import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/captions/domain/caption.dart';
import 'package:albino_client/features/captions/presentation/caption_controller.dart';
import 'package:flutter/foundation.dart';

/// 끝난 문장을 영상 하단의 창에 보여준다. (STT-04, STT-05)
///
/// 창을 표시하지 못해도 앱 안의 자막과 화면 번역에는 영향이 없다.
final class VideoCaptions extends ChangeNotifier {
  VideoCaptions(this._captions, {NativeChannel? channel})
    : _channel = channel ?? NativeChannel() {
    _captions.addListener(_captionsChanged);
  }

  /// 새 문장이 없을 때 마지막 자막을 남겨 두는 시간.
  static const showDuration = Duration(seconds: 6);

  final CaptionController _captions;
  final NativeChannel _channel;
  Caption? _last;
  Timer? _hideTimer;
  bool _visible = true;
  bool _shown = false;
  bool _disposed = false;

  /// 원문도 함께 보여줄지 여부. 다음 문장부터 적용한다.
  bool showOriginal = false;

  /// 자막을 띄울 창. null이면 사용 중인 프로그램이 있는 모니터에 띄운다.
  int? targetHandle;

  /// 마지막 자막을 창에 표시하지 못했을 때의 오류 코드.
  String? get errorCode => _errorCode;
  String? _errorCode;

  bool get visible => _visible;

  set visible(bool value) {
    if (value == _visible) return;
    _visible = value;
    if (!value) _hide();
    notifyListeners();
  }

  void _captionsChanged() {
    if (_captions.status != CaptionStatus.running) {
      _hide();
      return;
    }
    final caption = _captions.finals.lastOrNull;
    if (caption == null || identical(caption, _last)) return;
    _last = caption;
    if (_visible) unawaited(_show(caption));
  }

  Future<void> _show(Caption caption) async {
    final translated = caption.translatedText;
    final text = translated ?? caption.text;
    if (text.trim().isEmpty) return;
    _shown = true;
    _hideTimer?.cancel();
    _hideTimer = Timer(showDuration, _hide);
    String? error;
    try {
      await _channel.invoke<void>('caption.show', {
        'text': text,
        if (showOriginal && translated != null) 'original': caption.text,
        'targetHandle': ?targetHandle,
      });
    } on NativePlatformException catch (exception) {
      error = exception.code;
    }
    if (_disposed || error == _errorCode) return;
    _errorCode = error;
    notifyListeners();
  }

  void _hide() {
    _hideTimer?.cancel();
    _hideTimer = null;
    if (!_shown) return;
    _shown = false;
    unawaited(_hideWindow());
  }

  Future<void> _hideWindow() async {
    try {
      await _channel.invoke<void>('caption.hide');
    } on NativePlatformException {
      // 창은 앱이 끝날 때도 네이티브에서 정리한다.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _captions.removeListener(_captionsChanged);
    _hide();
    super.dispose();
  }
}
