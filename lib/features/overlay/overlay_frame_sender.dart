import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/features/overlay/translation_frame.dart';

/// The native renderer rejects duplicate or older frame IDs in a session.
final class OverlayFrameSender {
  OverlayFrameSender({NativeChannel? channel})
    : _channel = channel ?? NativeChannel();

  final NativeChannel _channel;

  Future<bool> send(TranslationFrame frame) async =>
      await _channel.invoke<bool>('overlay.setFrame', frame.toMap()) ?? false;

  Future<void> clear() async => _channel.invoke<void>('overlay.clearFrame');
}
