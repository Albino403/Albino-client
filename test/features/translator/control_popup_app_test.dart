import 'package:albino_client/features/translator/control_popup_app.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('albino/native');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  testWidgets('separate popup renders running design and forwards controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 464);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final commands = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'controlWindow.snapshot') {
        return {
          'revision': 1,
          'state': 'running',
          'busy': false,
          'original': false,
        };
      }
      if (call.method == 'controlWindow.command') {
        commands.add(call.arguments as String);
      }
      return null;
    });
    await tester.pumpWidget(const ControlPopupApp());
    await tester.pumpAndSettle();
    expect(find.text('● 번역 중'), findsOneWidget);
    expect(find.text('실시간 화면 번역'), findsOneWidget);
    // The popup engine does not receive results, so it shows none.
    expect(find.textContaining('최근 번역 결과'), findsNothing);
    expect(find.text('번역 시작'), findsNothing);
    await tester.tap(find.text('일시정지'));
    await tester.pumpAndSettle();
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('controlWindow.state', {
          'revision': 2,
          'state': 'paused',
          'busy': false,
          'original': false,
        }),
      ),
      null,
    );
    await tester.pumpAndSettle();
    expect(find.text('재개'), findsOneWidget);
    await tester.tap(find.text('재개'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is WindowsToggle && widget.label == '음성으로 듣기',
      ),
    );
    await tester.pumpAndSettle();
    for (final label in ['번역 위로 옮기기', '번역 위치 초기화']) {
      await tester.tap(find.byTooltip(label));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('번역 종료'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('작은 창 닫기'));
    await tester.pumpAndSettle();
    expect(commands, [
      'pauseToggle',
      'pauseToggle',
      'speech',
      'moveUp',
      'moveReset',
      'stop',
      'windowClosed',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('explains a minimized target in both sizes', (tester) async {
    tester.view.physicalSize = const Size(358, 462);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'controlWindow.snapshot') {
        return {
          'revision': 1,
          'state': 'running',
          'busy': false,
          'original': false,
          'target': 'Game',
          'minimized': true,
        };
      }
      if (call.method == 'controlWindow.collapse') {
        tester.view.physicalSize = const Size(358, 54);
      }
      return null;
    });
    await tester.pumpWidget(const ControlPopupApp());
    await tester.pumpAndSettle();
    expect(find.text('● 표시 대기'), findsOneWidget);
    expect(find.text('대상 창이 최소화됐어요'), findsOneWidget);
    expect(find.text('번역 종료'), findsOneWidget);
    await tester.tap(find.text('접기'));
    await tester.pumpAndSettle();
    expect(find.text('● 표시 대기'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (unsupported, title) in [
    ('exclusiveFullscreen', '전체 화면에서는 번역이 안 보일 수 있어요'),
    ('black', '화면이 계속 검게 보여요'),
  ]) {
    testWidgets('explains an unsupported screen: $unsupported', (tester) async {
      tester.view.physicalSize = const Size(358, 462);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'controlWindow.snapshot') {
          return {
            'revision': 1,
            'state': 'running',
            'busy': false,
            'original': false,
            'target': 'Game',
            'unsupported': unsupported,
          };
        }
        return null;
      });
      await tester.pumpWidget(const ControlPopupApp());
      await tester.pumpAndSettle();
      expect(find.text('● 표시 대기'), findsOneWidget);
      expect(find.text(title), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('collapses to one line and expands again', (tester) async {
    tester.view.physicalSize = const Size(360, 464);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sizes = <Object?>[];
    var failing = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'controlWindow.snapshot') {
        return {
          'revision': 1,
          'state': 'paused',
          'busy': false,
          'original': false,
          'target': '게임 창 · 예시',
        };
      }
      if (call.method == 'controlWindow.collapse') {
        if (failing) throw PlatformException(code: 'control_window_failed');
        sizes.add(call.arguments);
        // The native window border takes two pixels.
        tester.view.physicalSize = Size(358, call.arguments == true ? 54 : 462);
      }
      return null;
    });
    await tester.pumpWidget(const ControlPopupApp());
    await tester.pumpAndSettle();
    expect(find.text('게임 창 · 예시'), findsOneWidget);
    await tester.tap(find.text('접기'));
    await tester.pumpAndSettle();
    expect(find.text('번역 종료'), findsNothing);
    expect(find.text('재개'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('펼치기'));
    await tester.pumpAndSettle();
    expect(find.text('번역 종료'), findsOneWidget);
    expect(sizes, [true, false]);
    failing = true;
    await tester.tap(find.text('접기'));
    await tester.pumpAndSettle();
    expect(find.text('번역 종료'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
