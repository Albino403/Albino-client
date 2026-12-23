import 'package:albino_client/features/translator/desktop_flow_preview.dart';
import 'package:albino_client/features/translator/target_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('example flow selects a target and controls preview states', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: DesktopFlowPreview()));
    expect(find.textContaining('실제 창 선택, 캡처'), findsOneWidget);
    await tester.tap(find.text('대상 창 선택'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('목록 없음'));
    await tester.pumpAndSettle();
    expect(find.text('선택할 수 있는 창이 없어요'), findsOneWidget);
    await tester.tap(find.text('불러오는 중'));
    await tester.pumpAndSettle();
    expect(find.textContaining('잠시 후 창 목록이'), findsOneWidget);
    await tester.tap(find.text('예시 목록'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('게임 창 · 예시'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('target-start')));
    await tester.pumpAndSettle();
    expect(find.text('● 번역 중 · 예시'), findsOneWidget);
    await tester.ensureVisible(find.text('영역 지정'));
    await tester.tap(find.text('영역 지정'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('전체 영역'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('적용'));
    await tester.pumpAndSettle();
    expect(find.text('선택한 영역 · 예시'), findsOneWidget);
    await tester.ensureVisible(find.text('일시정지'));
    await tester.tap(find.text('일시정지'));
    await tester.pumpAndSettle();
    expect(find.text('● 일시정지 · 예시'), findsOneWidget);
    await tester.tap(find.text('접기'));
    await tester.pumpAndSettle();
    expect(find.text('펼치기'), findsOneWidget);
    await tester.tap(find.text('펼치기'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('번역 종료'));
    await tester.tap(find.text('번역 종료'));
    await tester.pumpAndSettle();
    expect(find.text('작은 제어 창 · 화면 예시'), findsNothing);
    await tester.tap(find.text('번역 시작 · 예시'));
    await tester.pumpAndSettle();
    expect(find.text('● 번역 중 · 예시'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact preview layout remains usable', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: DesktopFlowPreview()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('대상 창 선택'));
    await tester.pumpAndSettle();
    expect(find.textContaining('실제 실행 중인 창이 아닙니다'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(360, 464), Size(850, 500), Size(1280, 800)]) {
    testWidgets('example dialogs fit ${size.width}x${size.height}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: DesktopFlowPreview()));

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      Future<void> open(String item) async {
        await tap(find.byTooltip('예시 화면 열기'));
        await tap(find.text(item));
      }

      await open('오버레이·자막 예시');
      await tap(find.text('긴 번역문'));
      await tap(find.text('● 원본 보기로 비교'));
      expect(find.textContaining('모험가여'), findsNothing);
      await tap(find.text('영상 자막'));
      expect(find.text('이 마을에 손님이 온 건 오랜만이라네.'), findsOneWidget);
      await tap(find.text('원본 보기'));
      expect(find.textContaining('This village'), findsOneWidget);
      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();

      await open('오류·안내 예시');
      for (final status in ['접근 거부', '지원 제한', '표시 대기', '연결 실패']) {
        await tap(find.text(status));
      }
      await tap(find.byKey(const ValueKey('status-action')));
      expect(find.text('번역을 다시 요청하고 있어요'), findsOneWidget);
      await tap(find.text('문자 인식 없음'));
      await tap(find.byKey(const ValueKey('status-action')));
      expect(find.text('번역 영역 선택'), findsOneWidget);
      expect(
        tester.getRect(find.text('적용')).bottom,
        lessThanOrEqualTo(size.height),
      );
      await tap(find.text('취소'));

      await tap(find.text('대상 창 선택'));
      await tap(find.text('게임 창 · 예시'));
      await tap(find.byKey(const ValueKey('target-start')));
      expect(find.text('● 번역 중 · 예시'), findsOneWidget);
      await tap(find.text('접기'));
    });
  }

  testWidgets('searching clears a selection it hides', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: TargetDialog()));
    await tester.tap(find.text('게임 창 · 예시'));
    await tester.pumpAndSettle();
    TextButton start() => tester.widget<TextButton>(
      find.descendant(
        of: find.byKey(const ValueKey('target-start')),
        matching: find.byType(TextButton),
      ),
    );
    expect(start().onPressed, isNotNull);
    await tester.enterText(find.byType(TextField), '동영상');
    await tester.pumpAndSettle();
    expect(find.text('게임 창 · 예시'), findsNothing);
    expect(start().onPressed, isNull);
  });
}
