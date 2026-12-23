import 'dart:async';

import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/features/broadcast/broadcast_status.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:albino_client/features/translation/domain/translation_result.dart';
import 'package:flutter/foundation.dart';

/// The native side rejects more captions, or longer ones.
const _maxCaptions = 256;
const _maxCaptionLength = 500;

final class BroadcastSettings {
  const BroadcastSettings({
    required this.target,
    required this.platform,
    required this.address,
    required this.quality,
    required this.captions,
    required this.microphone,
  });

  final CaptureTarget target;
  final BroadcastPlatform platform;
  final String address;
  final BroadcastQuality quality;
  final bool captions;
  final bool microphone;
}

/// Measured values of a running broadcast.
final class BroadcastStats {
  const BroadcastStats({
    this.fps = 0,
    this.bitrateKbps = 0,
    this.droppedFrames = 0,
    this.reconnects = 0,
    this.sound = true,
    this.microphone = true,
    this.minimized = false,
  });

  factory BroadcastStats.fromMap(Map<Object?, Object?> map) => BroadcastStats(
    fps: readNativeValue<double>(map, 'fps'),
    bitrateKbps: readNativeValue<double>(map, 'bitrateKbps'),
    droppedFrames: readNativeValue<int>(map, 'droppedFrames'),
    reconnects: readNativeValue<int>(map, 'reconnects'),
    sound: readNativeValue<bool>(map, 'sound'),
    microphone: readNativeValue<bool>(map, 'microphone'),
    minimized: readNativeValue<bool>(map, 'minimized'),
  );

  final double fps;
  final double bitrateKbps;
  final int droppedFrames;
  final int reconnects;

  /// Whether the device is being recorded now.
  final bool sound;
  final bool microphone;

  /// Viewers see the last picture while the window is minimized.
  final bool minimized;
}

/// Starts, watches and ends the native broadcast.
///
/// The stream key is only passed on; it is never kept here.
final class BroadcastController extends ChangeNotifier {
  BroadcastController({
    NativeChannel? channel,
    this.interval = const Duration(milliseconds: 500),
  }) : _channel = channel ?? NativeChannel();

  final NativeChannel _channel;
  final Duration interval;

  Timer? _timer;
  bool _polling = false;
  bool _disposed = false;

  /// Tells replies for an ended broadcast from those for the current one.
  int _generation = 0;
  TranslationResult? _translation;

  /// Null while there is no broadcast to show.
  BroadcastPhase? get phase => _phase;
  BroadcastPhase? _phase;

  /// What the last broadcast was started with.
  BroadcastSettings? get settings => _settings;
  BroadcastSettings? _settings;

  BroadcastStats get stats => _stats;
  BroadcastStats _stats = const BroadcastStats();

  /// The latest picture sent to viewers as a small JPEG.
  Uint8List? get preview => _preview;
  Uint8List? _preview;

  /// Whether viewers can see translations now.
  bool get showsCaptions {
    final settings = _settings;
    final result = _translation;
    return isActive &&
        settings != null &&
        settings.captions &&
        result != null &&
        _areaOf(result, settings.target) != null;
  }

  bool get isActive => _phase != null && !_phase!.isFailure;

  /// Failures are reported by [phase].
  Future<void> start(BroadcastSettings settings, {required String key}) async {
    if (_disposed || isActive) return;
    final generation = ++_generation;
    _settings = settings;
    _stats = const BroadcastStats();
    _preview = null;
    _phase = BroadcastPhase.connecting;
    notifyListeners();
    try {
      await _channel.invoke<void>('stream.start', {
        'kind': settings.target.kind.name,
        'handle': settings.target.handle,
        'width': settings.quality.width,
        'height': settings.quality.height,
        'fps': settings.quality.fps,
        'bitrateKbps': settings.quality.bitrateKbps,
        'microphone': settings.microphone,
        'address': settings.address,
        'key': key,
      });
    } on NativePlatformException catch (error) {
      if (generation == _generation) _fail(error.code);
      return;
    }
    // A stop that came meanwhile was sent after the start.
    if (generation != _generation) return;
    unawaited(_sendCaptions());
    _timer = Timer.periodic(interval, (_) => unawaited(_poll()));
  }

  /// Ends the broadcast, or leaves the explanation of a failed one.
  Future<void> stop() async {
    if (_phase == null) return;
    _end();
    _phase = null;
    notifyListeners();
    await _stopNative();
  }

  /// Shows [result] to viewers when captions are on. Null removes them.
  void showTranslation(TranslationResult? result) {
    if (identical(result, _translation)) return;
    final before = _translation;
    _translation = result;
    // The same sentences come again for every frame that changed elsewhere.
    if (before != null &&
        result != null &&
        identical(before.items, result.items) &&
        before.captureInfo.targetBounds == result.captureInfo.targetBounds &&
        before.captureInfo.targetHandle == result.captureInfo.targetHandle) {
      return;
    }
    if (isActive) unawaited(_sendCaptions());
  }

  Future<void> _sendCaptions() async {
    final settings = _settings;
    if (settings == null || !settings.captions) return;
    final result = _translation;
    final area = result == null ? null : _areaOf(result, settings.target);
    try {
      await _channel.invoke<void>('stream.setCaptions', {
        'frameWidth': area?.width ?? 1,
        'frameHeight': area?.height ?? 1,
        'items': [
          if (result != null && area != null)
            for (final item
                in result.items
                    .where((item) => item.box.width > 0 && item.box.height > 0)
                    .take(_maxCaptions))
              {
                'text': String.fromCharCodes(
                  item.translatedText.runes.take(_maxCaptionLength),
                ),
                'x': item.box.x - area.x,
                'y': item.box.y - area.y,
                'width': item.box.width,
                'height': item.box.height,
              },
        ],
      });
    } on NativePlatformException {
      // The broadcast goes on without them; the status reports real failures.
    }
  }

  /// The broadcast picture in pixels of the translated frame, or null when the
  /// translated window is not part of it.
  static ScreenRect? _areaOf(TranslationResult result, CaptureTarget target) {
    final info = result.captureInfo;
    if (info.targetHandle == target.handle) {
      return ScreenRect(
        x: 0,
        y: 0,
        width: info.frameWidth,
        height: info.frameHeight,
      );
    }
    final window = info.targetBounds;
    final monitor = target.bounds;
    if (target.kind != CaptureTargetKind.monitor ||
        window.x >= monitor.x + monitor.width ||
        window.y >= monitor.y + monitor.height ||
        window.x + window.width <= monitor.x ||
        window.y + window.height <= monitor.y) {
      return null;
    }
    return ScreenRect(
      x: monitor.x - window.x,
      y: monitor.y - window.y,
      width: monitor.width,
      height: monitor.height,
    );
  }

  Future<void> _poll() async {
    if (_polling) return;
    _polling = true;
    final generation = _generation;
    try {
      final status = await _channel.invoke<Object?>('stream.status');
      if (generation != _generation) return;
      if (status is! Map<Object?, Object?>) {
        throw const FormatException('Expected a stream status.');
      }
      if (status['error'] case final String error) return _fail(error);
      final stats = BroadcastStats.fromMap(status);
      final phase = switch (status['state']) {
        'connecting' => BroadcastPhase.connecting,
        'live' => BroadcastPhase.live,
        'reconnecting' => BroadcastPhase.reconnecting,
        final state => throw FormatException('Unknown stream state: $state.'),
      };
      final preview = await _channel.invoke<Uint8List>('stream.readPreview');
      if (generation != _generation) return;
      _stats = stats;
      _phase = phase;
      _preview = preview ?? _preview;
      notifyListeners();
    } on NativePlatformException catch (error) {
      if (generation == _generation) _fail(error.code);
    } on FormatException {
      if (generation == _generation) _fail('invalid_native_response');
    } finally {
      _polling = false;
    }
  }

  void _fail(String code) {
    _end();
    _phase = BroadcastPhase.fromError(code);
    notifyListeners();
    unawaited(_stopNative());
  }

  void _end() {
    _generation++;
    _timer?.cancel();
    _timer = null;
    _preview = null;
  }

  Future<void> _stopNative() async {
    try {
      await _channel.invoke<void>('stream.stop');
    } on NativePlatformException {
      // The native side also ends the broadcast when the app closes.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    final running = isActive;
    _end();
    if (running) unawaited(_stopNative());
    super.dispose();
  }
}
