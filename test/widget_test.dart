import 'package:albino_client/app/app.dart';
import 'package:albino_client/core/config/app_config.dart';
import 'package:albino_client/features/translator/translation_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _app = AlbinoApp(
  config: AppConfig(environment: AppEnvironment.development, apiBaseUrl: null),
);

/// The first start asks for a window; its confirm button starts the session.
Future<void> _startWithTarget(WidgetTester tester) async {
  await tester.tap(find.text('번역 시작'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('게임 창 · 예시'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('target-start')));
  await tester.pumpAndSettle();
}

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
    expect(find.text('모드 선택'), findsOneWidget);
    expect(calls.where((c) => c.method == 'overlay.create'), isEmpty);
    await tester.tap(find.text('시작하기').first);
    await tester.pumpAndSettle();
    await _startWithTarget(tester);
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

  testWidgets('choosing a window comes before translating', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'overlay.setFrame' ? true : null;
    });
    await tester.pumpWidget(_app);
    await tester.tap(find.byKey(const ValueKey('nav-personal')));
    await tester.pumpAndSettle();
    expect(find.text('선택 전'), findsOneWidget);
    await tester.tap(find.text('번역 시작'));
    await tester.pumpAndSettle();
    expect(find.text('번역할 창 선택'), findsOneWidget);
    // The empty and loading frames stay in the development preview.
    expect(find.text('목록 없음'), findsNothing);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'overlay.create'), isEmpty);
    await _startWithTarget(tester);
    expect(find.text('게임 창 · 예시'), findsOneWidget);
    expect(find.text('번역 중 · 테스트'), findsOneWidget);
    final sync = calls.lastWhere((c) => c.method == 'controlWindow.sync');
    expect((sync.arguments as Map)['target'], '게임 창 · 예시');
    await tester.tap(find.text('종료'));
    await tester.pumpAndSettle();
    expect(find.text('대상 변경'), findsOneWidget);
    await tester.tap(find.text('번역 시작'));
    await tester.pumpAndSettle();
    expect(find.text('번역 중 · 테스트'), findsOneWidget);
  });

  for (final size in const [Size(360, 464), Size(1280, 800)]) {
    testWidgets('a failed start offers recovery at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var code = 'overlay_create_failed';
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'overlay.create' && code.isNotEmpty) {
          throw PlatformException(code: code);
        }
        return call.method == 'overlay.setFrame' ? true : null;
      });
      await tester.pumpWidget(_app);
      if (size.width > 850) {
        await tester.tap(find.byKey(const ValueKey('nav-personal')));
        await tester.pumpAndSettle();
      }
      await _startWithTarget(tester);
      final action = find.byKey(const ValueKey('status-action'));
      expect(action, findsOneWidget);
      expect(find.text('오류 코드 overlay_create_failed'), findsOneWidget);
      code = 'invalid_target';
      await tester.tap(action);
      await tester.pumpAndSettle();
      // A retry that fails again reports the new reason.
      expect(find.text('이 창은 현재 지원하지 않아요'), findsOneWidget);
      code = '';
      await tester.tap(action);
      await tester.pumpAndSettle();
      await tester.tap(find.text('동영상 창 · 예시'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('target-start')));
      await tester.pumpAndSettle();
      expect(action, findsNothing);
      expect(find.text('일시정지'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('desktop home opens personal translation and returns home', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app);
    expect(find.text('모드 선택'), findsOneWidget);
    await tester.tap(find.text('시작하기').first);
    await tester.pumpAndSettle();
    expect(find.text('개인 번역 모드'), findsOneWidget);
    expect(find.text('화면 미리보기'), findsOneWidget);
    expect(find.text('인식된 문장'), findsOneWidget);
    await tester.tap(find.text('홈'));
    await tester.pumpAndSettle();
    expect(find.text('모드 선택'), findsOneWidget);
  });

  testWidgets('desktop personal header fits at its compact breakpoint', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(850, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app);
    await tester.tap(find.text('시작하기').first);
    await tester.pumpAndSettle();
    expect(find.text('개발 진단 · UI 흐름'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop modes keep the sidebar and switch in place', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app);
    for (final (card, title) in [
      ('home-broadcast-card', '방송 모드'),
      ('home-accessibility-card', '접근성 모드'),
    ]) {
      await tester.tap(
        find.descendant(
          of: find.byKey(ValueKey(card)),
          matching: find.text('시작하기'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      expect(tester.getTopLeft(find.text(title)).dy, lessThan(40));
      expect(find.text('워크스페이스'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('nav-home')));
      await tester.pumpAndSettle();
      expect(find.text('모드 선택'), findsOneWidget);
    }
  });

  for (final size in const [
    Size(850, 500),
    Size(1024, 640),
    Size(1280, 760),
    Size(1920, 1040),
  ]) {
    testWidgets('desktop modes fit ${size.width}x${size.height}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'overlay.setFrame' ? true : null,
      );
      await tester.pumpWidget(_app);
      for (final section in ['broadcast', 'accessibility', 'personal']) {
        await tester.tap(find.byKey(ValueKey('nav-$section')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: section);
      }
      await _startWithTarget(tester);
      expect(find.text('작은 제어 창'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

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
    await _startWithTarget(tester);
    expect(find.text('● 번역 중 · 테스트'), findsOneWidget);
    expect(calls, contains('overlay.setFrame'));
    await tester.tap(find.text('일시정지'));
    await tester.pumpAndSettle();
    expect(find.text('● 일시정지 · 테스트'), findsOneWidget);
    await tester.tap(find.text('재개'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('번역 종료'));
    await tester.pumpAndSettle();
    expect(find.text('번역 시작'), findsOneWidget);
    expect(calls, contains('overlay.hide'));
  });

  for (final size in const [
    Size(1100, 700),
    Size(1280, 760),
    Size(1707, 1000),
    Size(2560, 1300),
  ]) {
    testWidgets('keeps Figma text metrics at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return call.method == 'overlay.setFrame' ? true : null;
      });
      await tester.pumpWidget(_app);
      await tester.tap(find.byKey(const ValueKey('nav-personal')));
      await tester.pumpAndSettle();
      await _startWithTarget(tester);

      expect(tester.takeException(), isNull);
      final preview = tester.getRect(find.byType(TranslationPreview));
      for (final label in ['아이템 상점', '마을 찾기', '환영합니다, 모험가님!']) {
        final text = find.descendant(
          of: find.byType(TranslationPreview),
          matching: find.text(label),
        );
        // The label text is not scaled together with the scene.
        expect(tester.getRect(text).height, 20);
        expect(preview.contains(tester.getRect(text).topLeft), isTrue);
        expect(preview.contains(tester.getRect(text).bottomRight), isTrue);
      }
      if (size.height >= 760) {
        expect(preview.bottom, lessThanOrEqualTo(size.height - 20));
      }
      for (final label in ['개인 번역 모드', '일시정지', '인식된 문장']) {
        final paragraph = tester.widget<RichText>(
          find.descendant(
            of: find.text(label),
            matching: find.byType(RichText),
          ),
        );
        expect(paragraph.text.style?.letterSpacing ?? 0, 0);
      }
      // Without a target window nothing may float over the desktop.
      expect(calls, isNot(contains('overlay.show')));
    });
  }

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

    final bounds = tester.getRect(find.byKey(const ValueKey('region-canvas')));
    await tester.dragFrom(
      bounds.topLeft + const Offset(30, 30),
      const Offset(110, 65),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('적용'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.left, greaterThanOrEqualTo(0));
    expect(result!.right, lessThanOrEqualTo(1));
    expect(result!.bottom, lessThanOrEqualTo(1));
  });
}
