import 'package:albino_client/app/app.dart';
import 'package:albino_client/core/config/app_config.dart';
import 'package:albino_client/features/translator/translation_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _app = AlbinoApp(
  config: AppConfig(environment: AppEnvironment.development, apiBaseUrl: null),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('albino/native');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  testWidgets('desktop starts one session shared with floating controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'overlay.setFrame' ? true : null;
    });
    Future<void> command(String value) async {
      await messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('control.command', value),
        ),
        null,
      );
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(_app);
    expect(find.text('언어와 장애의 장벽을 넘어'), findsOneWidget);
    expect(calls.where((c) => c.method == 'overlay.create'), isEmpty);
    await tester.tap(find.text('시작하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('번역 시작'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'overlay.create'), hasLength(1));
    expect(calls.any((c) => c.method == 'controlWindow.show'), isTrue);
    await command('pauseToggle');
    expect(find.text('일시정지'), findsOneWidget);
    await command('original');
    expect(calls.any((c) => c.method == 'overlay.hide'), isTrue);
    await command('pauseToggle');
    expect(find.text('번역 중 · 테스트'), findsOneWidget);
    await command('windowClosed');
    await tester.tap(find.text('작은 제어 창'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'controlWindow.show'), hasLength(2));
    expect(calls.where((c) => c.method == 'overlay.create'), hasLength(1));
    await command('stop');
    expect(find.text('번역 시작'), findsOneWidget);
    expect(calls.any((c) => c.method == 'controlWindow.hide'), isTrue);
  });

  testWidgets('desktop home opens personal translation and returns home', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app);
    expect(find.text('언어와 장애의 장벽을 넘어'), findsOneWidget);
    await tester.tap(find.text('시작하기'));
    await tester.pumpAndSettle();
    expect(find.text('개인 번역 모드'), findsOneWidget);
    expect(find.text('화면 미리보기'), findsOneWidget);
    expect(find.text('인식한 문장'), findsOneWidget);
    await tester.tap(find.text('홈'));
    await tester.pumpAndSettle();
    expect(find.text('언어와 장애의 장벽을 넘어'), findsOneWidget);
  });

  testWidgets(
    'fits the compact window and keeps overlay diagnostics reachable',
    (tester) async {
      tester.view.physicalSize = const Size(360, 464);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_app);
      expect(find.text('번역 시작'), findsOneWidget);
      await tester.tap(find.text('설정'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('개발 진단'));
      await tester.tap(find.text('개발 진단'));
      await tester.pumpAndSettle();
      expect(find.text('투명 오버레이 PoC'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('번역 시작'), findsOneWidget);
    },
  );

  testWidgets('shows compact translation controls and settings', (
    tester,
  ) async {
    await tester.pumpWidget(_app);

    expect(find.text('알비노'), findsOneWidget);
    expect(find.text('원본 언어'), findsOneWidget);
    expect(find.text('대상 언어'), findsOneWidget);
    expect(find.text('번역 시작'), findsOneWidget);

    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    expect(find.text('초기화'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, '취소'));
    await tester.pumpAndSettle();
  });

  testWidgets('controls the mock overlay session', (tester) async {
    tester.view.physicalSize = const Size(360, 464);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return call.method == 'overlay.setFrame' ? true : null;
    });
    await tester.pumpWidget(_app);
    await tester.ensureVisible(find.text('번역 시작'));
    await tester.tap(find.text('번역 시작'));
    await tester.pumpAndSettle();
    expect(find.text('● 번역 중 · 테스트'), findsOneWidget);
    expect(calls, contains('overlay.setFrame'));
    await tester.tap(find.text('일시정지'));
    await tester.pumpAndSettle();
    expect(find.text('일시정지'), findsOneWidget);
    await tester.tap(find.text('재개'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('번역 끄기'));
    await tester.pumpAndSettle();
    expect(find.text('번역 시작'), findsOneWidget);
    expect(calls, contains('overlay.hide'));
  });

  testWidgets('region selection returns a normalized rectangle', (
    tester,
  ) async {
    Rect? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showDialog<Rect>(
                context: context,
                builder: (context) => const RegionPreviewDialog(),
              );
            },
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();

    final bounds = tester.getRect(find.byType(TranslationPreview));
    await tester.dragFrom(
      bounds.topLeft + const Offset(30, 30),
      const Offset(110, 65),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.left, greaterThanOrEqualTo(0));
    expect(result!.right, lessThanOrEqualTo(1));
    expect(result!.bottom, lessThanOrEqualTo(1));
  });
}
