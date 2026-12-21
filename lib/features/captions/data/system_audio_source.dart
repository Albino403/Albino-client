import 'dart:typed_data';

import 'package:albino_client/core/platform/native_channel.dart';

abstract final class AudioErrorCode {
  /// 소리 출력 장치가 없다.
  static const unsupported = 'audio_unsupported';

  /// 듣고 있던 출력 장치가 바뀌거나 분리되었다.
  static const deviceLost = 'audio_device_lost';
  static const failed = 'audio_failed';
}

/// PC에서 재생되는 소리를 16kHz mono 16-bit PCM으로 읽는다.
final class SystemAudioSource {
  const SystemAudioSource(this._channel);

  final NativeChannel _channel;

  Future<void> start() => _channel.invoke<void>('audio.start');

  /// 이전에 읽은 뒤로 쌓인 소리. 재생 중인 소리가 없으면 무음이 들어 있다.
  Future<Uint8List> read() async =>
      await _channel.invoke<Uint8List>('audio.read') ?? Uint8List(0);

  Future<void> stop() => _channel.invoke<void>('audio.stop');
}
