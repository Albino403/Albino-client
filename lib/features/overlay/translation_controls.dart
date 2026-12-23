import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:flutter/material.dart';

/// Temporary controls shared by the test screen and control window.
class TranslationControls extends StatelessWidget {
  const TranslationControls({required this.session, super.key});

  final TranslationSession session;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '번역 상태 ${session.state.name}${session.errorCode == null ? '' : ' / ${session.errorCode}'}',
        ),
        for (final action in <String, Future<void> Function()>{
          '번역 시작': session.start,
          '일시정지': session.pause,
          '재개': session.resume,
          '번역 종료': session.stop,
          '원본 보기 전환': session.toggleOriginal,
          '오버레이 표시': () => session.setVisible(true),
          '오버레이 숨김': () => session.setVisible(false),
          '다음 Mock 프레임': session.nextMockFrame,
        }.entries)
          TextButton(
            onPressed: session.busy ? null : action.value,
            child: Text(action.key),
          ),
      ],
    ),
  );
}
