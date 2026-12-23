import 'package:albino_client/features/translator/broadcast_preview.dart';
import 'package:albino_client/features/translator/broadcast_status.dart';
import 'package:albino_client/features/translator/translation_preview.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const address = ValueKey('broadcast-address');
  const streamKey = ValueKey('broadcast-key');
  const primary = ValueKey('broadcast-primary');

  Future<void> pump(
    WidgetTester tester, {
    bool states = false,
    Size size = const Size(1004, 760),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BroadcastPreview(showStateExamples: states),
          ),
        ),
      ),
    );
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  TextField field(WidgetTester tester, Key key) =>
      tester.widget<TextField>(find.byKey(key));

  testWidgets('preparing is a labelled draft without OBS or decided defaults', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('디자인 초안'), findsOneWidget);
    expect(find.textContaining('아직 실제 송출 기능과 연결되지 않았어요'), findsOneWidget);
    expect(find.textContaining('기본값은 아직 정해지지 않았어요'), findsOneWidget);
    expect(find.textContaining('OBS'), findsNothing);
    expect(find.textContaining('개발 진단'), findsNothing);
    expect(find.text('화질을 선택하세요'), findsOneWidget);
    expect(find.byType(TranslationPreview), findsNothing);
  });

  testWidgets('the stream key is hidden, never prefilled and platform bound', (
    tester,
  ) async {
    await pump(tester);
    expect(field(tester, streamKey).obscureText, isTrue);
    expect(field(tester, streamKey).controller!.text, isEmpty);
    expect(field(tester, address).controller!.text, startsWith('rtmp://'));
    await tester.enterText(find.byKey(streamKey), 'abc');
    await tap(tester, find.text('치지직'));
    expect(field(tester, streamKey).controller!.text, isEmpty);
    expect(field(tester, address).controller!.text, isEmpty);
  });

  testWidgets('start asks for missing input, then opens only an example', (
    tester,
  ) async {
    final calls = <String>[];
    const channel = MethodChannel('albino/native');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await pump(tester);
    await tap(tester, find.byKey(primary));
    expect(find.text('확인이 필요해요: 방송할 화면, 스트림 키, 화질'), findsOneWidget);

    await tap(tester, find.text('모니터'));
    await tap(tester, find.text('모니터 1 · 예시'));
    await tester.enterText(find.byKey(streamKey), 'abc');
    await tap(tester, find.byKey(const ValueKey('broadcast-quality')));
    await tap(tester, find.text('720p · 30fps · 4500 kbps').last);
    expect(find.text('ITEM SHOP'), findsOneWidget);
    await tap(
      tester,
      find.byWidgetPredicate(
        (w) => w is WindowsToggle && w.label == '번역 자막 넣기',
      ),
    );
    expect(find.text('아이템 상점'), findsOneWidget);

    await tap(tester, find.byKey(primary));
    expect(find.text('방송 중 · 예시'), findsOneWidget);
    expect(find.textContaining('실제 방송은 시작되지 않았고'), findsOneWidget);
    expect(find.text('모니터 1 · 예시'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(3));
    expect(find.textContaining('abc'), findsNothing);

    await tap(tester, find.text('방송 중지'));
    expect(find.text('방송 설정'), findsOneWidget);
    expect(calls, isEmpty);
  });

  for (final size in const [
    Size(574, 440),
    Size(748, 580),
    Size(1004, 760),
    Size(1644, 1000),
  ]) {
    testWidgets('every state fits a ${size.width} wide page', (tester) async {
      await pump(tester, states: true, size: size);
      expect(tester.takeException(), isNull);
      for (final phase in BroadcastPhase.values) {
        await tap(tester, find.text(phase.label));
        expect(find.text(phase.title), findsOneWidget);
        expect(find.text('${phase.label} · 예시'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: phase.name);
      }
      await tap(tester, find.text('네트워크 오류'));
      await tap(tester, find.byKey(primary));
      expect(find.text('재연결 중 · 예시'), findsOneWidget);
      await tap(tester, find.text('키 오류'));
      await tap(tester, find.text('방송 설정으로 돌아가기'));
      expect(find.text('방송 설정'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
