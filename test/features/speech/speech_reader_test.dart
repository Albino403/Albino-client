import 'package:albino_client/features/speech/speech_reader.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('albino/native');
  const poll = Duration(milliseconds: 200);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<String> spoken;
  late List<int> rates;
  late int stops;
  late bool speaking;
  String? errorCode;
  late SpeechReader reader;

  setUp(() {
    spoken = [];
    rates = [];
    stops = 0;
    speaking = false;
    errorCode = null;
    reader = SpeechReader();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (errorCode case final code?) throw PlatformException(code: code);
      switch (call.method) {
        case 'speech.speak':
          final arguments = call.arguments as Map;
          spoken.add(arguments['text'] as String);
          rates.add(arguments['rate'] as int);
          speaking = true;
        case 'speech.stop':
          stops++;
          speaking = false;
        case 'speech.isSpeaking':
          return speaking;
      }
      return null;
    });
  });
  tearDown(() {
    reader.dispose();
    messenger.setMockMethodCallHandler(channel, null);
  });

  Future<void> finish(WidgetTester tester) async {
    speaking = false;
    await tester.pump(poll);
    await tester.pump();
  }

  testWidgets('reads new sentences one at a time and only once', (
    tester,
  ) async {
    reader
      ..start()
      ..showSentences(['하나', ' ', '둘']);
    await tester.pump();
    expect(spoken, ['하나']);
    expect(reader.phase, SpeechPhase.speaking);
    expect(reader.current, '하나');
    await tester.pump(poll * 3);
    expect(spoken, ['하나']);

    await finish(tester);
    expect(spoken, ['하나', '둘']);
    await finish(tester);
    expect(reader.phase, SpeechPhase.waiting);
    reader.showSentences(['하나', '둘']);
    await tester.pump();
    expect(spoken, hasLength(2));
  });

  testWidgets('drops sentences that left the screen before their turn', (
    tester,
  ) async {
    reader
      ..start()
      ..showSentences(['하나', '사라짐']);
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      reader.showSentences(['새 문장']);
    }
    await finish(tester);
    expect(spoken, ['하나', '새 문장']);
    await finish(tester);
  });

  testWidgets('a flickering sentence is not repeated but a returning one is', (
    tester,
  ) async {
    reader
      ..start()
      ..showSentences(['메뉴']);
    await finish(tester);
    reader
      ..showSentences([])
      ..showSentences(['메뉴']);
    await tester.pump();
    expect(spoken, ['메뉴']);
    for (var i = 0; i < 3; i++) {
      reader.showSentences([]);
    }
    reader.showSentences(['메뉴']);
    await tester.pump();
    expect(spoken, ['메뉴', '메뉴']);
    await finish(tester);
  });

  testWidgets('turning off silences at once and on reads the screen', (
    tester,
  ) async {
    reader.showSentences(['꺼져 있을 때']);
    await tester.pump();
    expect(spoken, isEmpty);
    reader
      ..start()
      ..showSentences(['꺼져 있을 때', '다음']);
    await tester.pump();
    await reader.stop();
    expect(stops, 1);
    expect(reader.phase, SpeechPhase.off);
    await tester.pump(poll * 3);
    expect(spoken, ['꺼져 있을 때']);

    for (var i = 0; i < 3; i++) {
      reader.showSentences(['지금 화면']);
    }
    reader.start();
    await tester.pump();
    expect(spoken.last, '지금 화면');
    await reader.stop();
    expect(reader.phase, SpeechPhase.off);
  });

  testWidgets('clearing silences the old screen and stays on', (tester) async {
    reader
      ..start()
      ..showSentences(['하나', '둘']);
    await tester.pump();
    reader.clear();
    await tester.pump(poll * 2);
    expect(stops, 1);
    expect(spoken, ['하나']);
    expect(reader.phase, SpeechPhase.waiting);
    reader.showSentences(['하나']);
    await tester.pump();
    expect(spoken, ['하나', '하나']);
    await finish(tester);

    await reader.stop();
    reader.clear();
    expect(reader.phase, SpeechPhase.off);
  });

  testWidgets('previews at the chosen speed without turning reading on', (
    tester,
  ) async {
    reader
      ..speed = SpeechSpeed.fast
      ..preview('예시');
    await tester.pump();
    expect(spoken, ['예시']);
    expect(rates, [SpeechSpeed.fast.rate]);
    expect(reader.isOn, isFalse);
    reader.showSentences(['번역문']);
    await finish(tester);
    expect(spoken, ['예시']);
    expect(reader.phase, SpeechPhase.off);

    reader.start();
    await tester.pump();
    expect(spoken.last, '번역문');
    reader.preview('예시');
    await tester.pump();
    expect(spoken.last, '예시');
    await finish(tester);
    expect(reader.phase, SpeechPhase.waiting);
    expect(spoken, hasLength(3));
  });

  testWidgets('reports a missing voice and can be started again', (
    tester,
  ) async {
    errorCode = SpeechReader.voiceMissing;
    reader
      ..start()
      ..preview('미리 듣기');
    await tester.pump();
    expect(reader.phase, SpeechPhase.error);
    expect(reader.errorCode, SpeechReader.voiceMissing);

    errorCode = null;
    reader
      ..start()
      ..preview('미리 듣기');
    await tester.pump();
    expect(spoken, ['미리 듣기']);
    expect(reader.errorCode, isNull);
    await finish(tester);
  });

  group('natural voice', () {
    late List<String> calls;

    setUp(() {
      calls = [];
      reader.dispose();
      reader = SpeechReader(modelFolder: r'C:\model');
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'speech.isSpeaking') return speaking;
        final arguments = call.arguments as Map?;
        final value = arguments?['text'] ?? arguments?['modelFolder'];
        calls.add([call.method, ?value].join(' '));
        if (errorCode case final code?) throw PlatformException(code: code);
        if (call.method == 'speech.speak') speaking = true;
        return null;
      });
    });

    testWidgets('is in memory only while reading is on', (tester) async {
      reader.start();
      await tester.pump();
      expect(calls, [r'speech.load C:\model']);
      reader.clear();
      await tester.pump();
      expect(calls, hasLength(1));
      await reader.stop();
      expect(calls.skip(1), ['speech.stop', 'speech.release']);

      calls.clear();
      reader.preview('예시');
      await tester.pump();
      expect(calls, [r'speech.load C:\model', 'speech.speak 예시']);
      await finish(tester);
      expect(calls.last, 'speech.release');
    });

    testWidgets('leaves memory when clearing ends a preview', (tester) async {
      reader.preview('예시');
      await tester.pump();
      reader.clear();
      await tester.pump();
      expect(calls.skip(2), ['speech.stop', 'speech.release']);
    });

    testWidgets('stays in memory for a preview that starts during a stop', (
      tester,
    ) async {
      reader.preview('예시');
      await tester.pump();
      reader
        ..clear()
        ..preview('다시');
      await tester.pump();
      expect(calls.last, 'speech.speak 다시');
      expect(calls, isNot(contains('speech.release')));
      await finish(tester);
      expect(calls.last, 'speech.release');
    });

    testWidgets('prepares the next sentence once during the current one', (
      tester,
    ) async {
      reader
        ..start()
        ..showSentences(['하나', '둘', '셋']);
      await tester.pump();
      reader.showSentences(['하나', '둘', '셋']);
      await tester.pump();
      expect(calls.skip(1), ['speech.speak 하나', 'speech.prepare 둘']);
      await finish(tester);
      expect(calls.skip(3), ['speech.speak 둘', 'speech.prepare 셋']);
      await finish(tester);
      expect(calls.last, 'speech.speak 셋');
      reader.showSentences(['넷']);
      await tester.pump();
      expect(calls.last, 'speech.prepare 넷');
      await reader.stop();
    });

    testWidgets('does not report a failure to load', (tester) async {
      errorCode = 'invalid_speech_model';
      reader.start();
      await tester.pump();
      expect(reader.phase, SpeechPhase.waiting);
      expect(reader.errorCode, isNull);
    });
  });
}
