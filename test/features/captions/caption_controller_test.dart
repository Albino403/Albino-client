import 'dart:async';

import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/features/captions/data/audio_stream_api.dart';
import 'package:albino_client/features/captions/data/system_audio_source.dart';
import 'package:albino_client/features/captions/domain/caption.dart';
import 'package:albino_client/features/captions/presentation/caption_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _hello = Caption(text: 'Hello', translatedText: '안녕', isFinal: true);
const _partial = Caption(text: 'Wor', translatedText: null, isFinal: false);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const methodChannel = MethodChannel(NativeChannel.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<String> calls;
  late List<StreamController<Caption>> connections;
  late int sentBytes;
  late CaptionController controller;
  String? startError;

  setUp(() {
    calls = [];
    connections = [];
    sentBytes = 0;
    startError = null;
    messenger.setMockMethodCallHandler(methodChannel, (call) async {
      calls.add(call.method);
      if (call.method == 'audio.start') {
        if (startError case final code?) {
          throw PlatformException(code: code);
        }
      }
      return call.method == 'audio.read' ? Uint8List(320) : null;
    });
    controller = CaptionController(
      audio: SystemAudioSource(NativeChannel()),
      connect: (_) async {
        final captions = StreamController<Caption>();
        connections.add(captions);
        return AudioConnection(
          captions: captions.stream,
          send: (pcm) => sentBytes += pcm.length,
          close: () async {},
        );
      },
      readInterval: const Duration(milliseconds: 1),
      firstRetryDelay: const Duration(milliseconds: 1),
    );
  });
  tearDown(() {
    controller.dispose();
    messenger.setMockMethodCallHandler(methodChannel, null);
  });

  Future<void> until(bool Function() condition) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!condition()) {
      if (DateTime.now().isAfter(deadline)) {
        fail('The expected state was not reached.');
      }
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  test('sends sound and shows captions', () async {
    controller.start();
    await until(() => sentBytes > 0);
    connections.single
      ..add(_partial)
      ..add(_hello)
      ..add(_partial);
    await until(() => controller.finals.isNotEmpty);
    await until(() => controller.partial != null);
    expect(controller.finals.single.translatedText, '안녕');
  });

  test('stops recording while paused and keeps captions', () async {
    controller.start();
    await until(() => sentBytes > 0);
    connections.single.add(_hello);
    await until(() => controller.finals.isNotEmpty);

    controller.pause();
    await until(() => calls.last == 'audio.stop');
    final sent = sentBytes;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(sentBytes, sent);
    expect(controller.finals, hasLength(1));

    controller.resume();
    await until(() => sentBytes > sent);
    expect(connections, hasLength(2));
  });

  test('reconnects after a disconnect and then gives up', () async {
    controller.start();
    await until(() => sentBytes > 0);
    await connections.last.close();
    await until(() => connections.length == 2);
    expect(controller.status, CaptionStatus.running);

    while (controller.status == CaptionStatus.running) {
      final last = connections.last;
      if (!last.isClosed) {
        unawaited(last.close());
      }
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    expect(controller.status, CaptionStatus.failed);
    expect(controller.error?.code, ApiErrorCode.network);
    expect(connections, hasLength(4));
  });

  test('fails without retrying when there is no output device', () async {
    startError = AudioErrorCode.unsupported;
    controller.start();
    await until(() => controller.status == CaptionStatus.failed);
    expect(controller.error?.code, AudioErrorCode.unsupported);
    expect(connections, hasLength(1));
    expect(sentBytes, 0);
  });
}
