import 'package:albino_client/core/platform/native_channel.dart';
import 'package:albino_client/core/platform/native_platform_exception.dart';
import 'package:albino_client/core/platform/platform_text.dart';
import 'package:albino_client/features/broadcast/broadcast_controller.dart';
import 'package:albino_client/features/broadcast/broadcast_screen.dart';
import 'package:albino_client/features/broadcast/broadcast_status.dart';
import 'package:albino_client/features/capture/domain/capture_target.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const address = ValueKey('broadcast-address');
  const streamKey = ValueKey('broadcast-key');
  const primary = ValueKey('broadcast-primary');
  const source = ValueKey('broadcast-source');
  const channel = MethodChannel(NativeChannel.channelName);

  CaptureTarget target(CaptureTargetKind kind, int handle, String title) =>
      CaptureTarget(
        kind: kind,
        handle: handle,
        title: title,
        bounds: const ScreenRect(x: 0, y: 0, width: 1920, height: 1080),
        dpi: 96,
        isPrimary: kind == CaptureTargetKind.monitor,
      );
  final targets = [
    target(CaptureTargetKind.monitor, 1, r'\\.\DISPLAY1'),
    target(CaptureTargetKind.window, 2, '게임 창'),
  ];

  late BroadcastController controller;
  late List<MethodCall> calls;
  Map<String, Object?> status = const {};

  Map<String, Object?> live() => {
    'state': 'live',
    'fps': 29.97,
    'bitrateKbps': 5998.4,
    'droppedFrames': 3,
    'reconnects': 1,
    'sound': true,
    'microphone': false,
    'minimized': false,
  };

  Future<void> pump(
    WidgetTester tester, {
    bool states = false,
    Size size = const Size(1004, 900),
    String? targetsError,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    calls = [];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'stream.status' ? status : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    controller = BroadcastController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BroadcastScreen(
              controller: controller,
              loadTargets: () async => targetsError == null
                  ? targets
                  : throw NativePlatformException(
                      code: targetsError,
                      message: '',
                    ),
              showStateExamples: states,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> chooseWindow(WidgetTester tester) async {
    await tap(tester, find.byKey(source));
    await tap(tester, find.text('게임 창').last);
  }

  TextField field(WidgetTester tester, Key key) =>
      tester.widget<TextField>(find.byKey(key));

  testWidgets('the stream key is hidden, never prefilled and platform bound', (
    tester,
  ) async {
    await pump(tester);
    expect(find.textContaining('예시'), findsNothing);
    expect(field(tester, streamKey).obscureText, isTrue);
    expect(field(tester, streamKey).controller!.text, isEmpty);
    expect(field(tester, address).controller!.text, startsWith('rtmp://'));
    await tester.enterText(find.byKey(streamKey), 'abc');
    await tap(tester, find.text('치지직'));
    expect(field(tester, streamKey).controller!.text, isEmpty);
    expect(field(tester, address).controller!.text, isEmpty);
    controller.dispose();
  });

  testWidgets('start asks for missing input and sends nothing', (tester) async {
    await pump(tester);
    await tap(tester, find.text('치지직'));
    await tap(tester, find.byKey(primary));
    expect(find.text('확인이 필요해요: 방송할 화면, 송출 주소, 스트림 키'), findsOneWidget);
    expect(calls, isEmpty);
    controller.dispose();
  });

  testWidgets('broadcasts the chosen window and shows measured values', (
    tester,
  ) async {
    await pump(tester);
    await chooseWindow(tester);
    await tester.enterText(find.byKey(streamKey), ' abc ');
    status = live();
    await tap(tester, find.byKey(primary));
    final start = calls.first.arguments as Map<Object?, Object?>;
    expect(start['handle'], 2);
    expect(start['key'], 'abc');
    expect(start['microphone'], isFalse);

    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('방송 중'), findsOneWidget);
    expect(find.text('게임 창'), findsOneWidget);
    expect(find.text('5998 kbps'), findsOneWidget);
    expect(find.text('3장'), findsOneWidget);
    expect(find.text('켜짐 · 번역 중인 화면 없음'), findsOneWidget);
    expect(find.textContaining('abc'), findsNothing);

    status = {...live(), 'minimized': true};
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.textContaining('최소화'), findsOneWidget);

    await tap(tester, find.text('방송 중지'));
    expect(calls.last.method, 'stream.stop');
    expect(find.text('방송 설정'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('a lost network can be tried again, a wrong key cannot', (
    tester,
  ) async {
    await pump(tester);
    await chooseWindow(tester);
    await tester.enterText(find.byKey(streamKey), 'abc');
    status = {'state': 'failed', 'error': 'stream_network_lost'};
    await tap(tester, find.byKey(primary));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text(BroadcastPhase.networkLost.title), findsOneWidget);

    status = {'state': 'failed', 'error': 'stream_rejected'};
    await tap(tester, find.text('다시 시작'));
    expect(calls.where((call) => call.method == 'stream.start'), hasLength(2));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text(BroadcastPhase.invalidKey.title), findsOneWidget);
    expect(find.text('다시 시작'), findsNothing);
    await tap(tester, find.text('방송 설정으로 돌아가기'));
    expect(field(tester, streamKey).controller!.text, 'abc');
    controller.dispose();
  });

  testWidgets('monitors get readable names and a wider warning', (
    tester,
  ) async {
    await pump(tester);
    await tap(tester, find.text('모니터'));
    expect(find.textContaining('알림·메신저'), findsOneWidget);
    await tap(tester, find.byKey(source));
    expect(find.text('모니터 1 · 주 모니터'), findsWidgets);
    expect(find.textContaining('DISPLAY'), findsNothing);
    controller.dispose();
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
      await tap(tester, find.text('방송 설정으로 돌아가기'));
      expect(find.text('방송 설정'), findsOneWidget);
      expect(calls, isEmpty);
      controller.dispose();
    });
  }

  testWidgets('explains how to allow screen recording on macOS', (
    tester,
  ) async {
    await pump(tester, targetsError: 'capture_access_denied');
    expect(find.text(PlatformText.macCapturePermission), findsOneWidget);
    controller.dispose();
  });
}
