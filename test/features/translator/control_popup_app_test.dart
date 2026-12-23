import 'package:albino_client/features/translator/control_popup_app.dart';
import 'package:flutter/material.dart';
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
    expect(find.text('● 번역 중 · 테스트'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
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
    await tester.tap(find.text('번역 끄기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('작은 창 닫기'));
    await tester.pumpAndSettle();
    expect(commands, ['pauseToggle', 'pauseToggle', 'stop', 'windowClosed']);
    expect(tester.takeException(), isNull);
  });
}
