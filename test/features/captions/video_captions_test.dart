import 'dart:async';

import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/features/captions/data/audio_stream_api.dart';
import 'package:albino_client/features/captions/data/system_audio_source.dart';
import 'package:albino_client/features/captions/domain/caption.dart';
import 'package:albino_client/features/captions/presentation/caption_controller.dart';
import 'package:albino_client/features/captions/presentation/video_captions.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _hello = Caption(text: 'Hello', translatedText: '안녕', isFinal: true);

void main() {
  const channel = MethodChannel('albino/native');
  final calls = <MethodCall>[];
  late StreamController<Caption> server;
  late CaptionController captions;
  late VideoCaptions video;
  String? failure;

  /// Runs [body] with a started caption stream on the fake clock.
  void videoTest(String name, Future<void> Function(WidgetTester) body) =>
      testWidgets(name, (tester) async {
        calls.clear();
        failure = null;
        final messenger = tester.binding.defaultBinaryMessenger;
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method.startsWith('caption.')) {
            calls.add(call);
            if (failure case final code?) throw PlatformException(code: code);
          }
          return null;
        });
        captions = CaptionController(
          audio: SystemAudioSource(NativeChannel()),
          connect: (_) async {
            server = StreamController<Caption>();
            return AudioConnection(
              captions: server.stream,
              send: (_) {},
              close: () async {},
            );
          },
        );
        video = VideoCaptions(captions);
        captions.start();
        await tester.pump();
        await body(tester);
        video.dispose();
        captions.dispose();
        await tester.pump(const Duration(seconds: 1));
      });

  Future<void> say(WidgetTester tester, Caption caption) async {
    server.add(caption);
    await tester.pump();
  }

  videoTest('shows finished sentences only and hides after a silence', (
    tester,
  ) async {
    await say(
      tester,
      const Caption(text: 'Hel', translatedText: null, isFinal: false),
    );
    expect(calls, isEmpty);

    await say(tester, _hello);
    expect(calls.single.method, 'caption.show');
    expect(calls.single.arguments, {'text': '안녕'});

    // A new sentence starts the time again.
    await tester.pump(const Duration(seconds: 4));
    await say(
      tester,
      const Caption(text: 'Bye', translatedText: '잘 가', isFinal: true),
    );
    await tester.pump(const Duration(seconds: 4));
    expect(calls.map((call) => call.method), ['caption.show', 'caption.show']);
    await tester.pump(const Duration(seconds: 2));
    expect(calls.last.method, 'caption.hide');
  });

  videoTest('shows both languages over the chosen window', (tester) async {
    video
      ..showOriginal = true
      ..targetHandle = 42;
    await say(tester, _hello);
    expect(calls.single.arguments, {
      'text': '안녕',
      'original': 'Hello',
      'targetHandle': 42,
    });
    // An untranslated sentence is not repeated on both lines.
    await say(
      tester,
      const Caption(text: 'Wait', translatedText: null, isFinal: true),
    );
    expect(calls.last.arguments, {'text': 'Wait', 'targetHandle': 42});
  });

  videoTest('hides on pause and when the user hides it', (tester) async {
    await say(tester, _hello);
    captions.pause();
    await tester.pump();
    expect(calls.last.method, 'caption.hide');

    captions.resume();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(calls, hasLength(2), reason: 'an old sentence is not shown again');
    await say(
      tester,
      const Caption(text: 'Again', translatedText: '다시', isFinal: true),
    );
    video.visible = false;
    await say(
      tester,
      const Caption(text: 'Secret', translatedText: '비밀', isFinal: true),
    );
    expect(calls.map((call) => call.method).skip(2), [
      'caption.show',
      'caption.hide',
    ]);
  });

  videoTest('reports a failure until a caption is shown again', (tester) async {
    failure = 'caption_failed';
    await say(tester, _hello);
    expect(video.errorCode, 'caption_failed');
    expect(captions.status, CaptionStatus.running);
    failure = null;
    await say(
      tester,
      const Caption(text: 'Bye', translatedText: '잘 가', isFinal: true),
    );
    expect(video.errorCode, isNull);
  });
}
