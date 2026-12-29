import 'package:albino_client/core/theme/app_colors.dart';
import 'package:albino_client/core/theme/app_theme.dart';
import 'package:albino_client/features/overlay/translation_session.dart';
import 'package:albino_client/features/settings/domain/translation_mode.dart';
import 'package:albino_client/features/translator/compact_popup.dart';
import 'package:albino_client/features/translator/control_popup_controller.dart';
import 'package:albino_client/features/translator/floating_control_panel.dart';
import 'package:albino_client/features/translator/status_card.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

class ControlPopupApp extends StatefulWidget {
  const ControlPopupApp({super.key});

  @override
  State<ControlPopupApp> createState() => _ControlPopupAppState();
}

class _ControlPopupAppState extends State<ControlPopupApp> {
  final _controller = ControlPopupController();

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    home: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (!_controller.ready) {
          return Scaffold(
            body: Center(
              child: _controller.errorCode == null
                  ? const CircularProgressIndicator()
                  : TextButton(
                      onPressed: _controller.load,
                      child: const Text('연결 다시 시도'),
                    ),
            ),
          );
        }
        final notice = StatusInfos.forRunning(
          minimized: _controller.minimized,
          unsupported: _controller.unsupported,
          retrying: _controller.retrying,
        );
        final locked = _controller.busy || _controller.sending;
        if (_controller.collapsed) {
          return WindowsTheme(
            child: Scaffold(
              backgroundColor: AppColors.night,
              body: FloatingControlBar(
                paused: _controller.state == TranslationState.paused,
                waiting: StatusInfos.waitingLabel(notice),
                original: _controller.original,
                note: null,
                target: _controller.errorCode == null
                    ? _controller.target ?? '선택한 창'
                    : '제어 요청 실패',
                onOriginal: locked
                    ? null
                    : () => _controller.command('original'),
                onPauseToggle: locked
                    ? null
                    : () => _controller.command('pauseToggle'),
                onExpand: () => _controller.setCollapsed(false),
                onDrag: _controller.drag,
              ),
            ),
          );
        }
        return CompactPopup(
          target: _controller.target,
          onCollapse: () => _controller.setCollapsed(true),
          state: _controller.state,
          waiting: StatusInfos.waitingLabel(notice),
          original: _controller.original,
          busy: locked,
          onPause: () => _controller.command('pauseToggle'),
          onResume: () => _controller.command('pauseToggle'),
          onStop: () => _controller.command('stop'),
          onOriginal: () => _controller.command('original'),
          speech: _controller.speech,
          onSpeech: () => _controller.command('speech'),
          onMove: (move) => _controller.command(move.command),
          onClose: () => _controller.command('windowClosed'),
          onDrag: _controller.drag,
          source: '자동 감지',
          languages: _controller.languages,
          mode: TranslationMode.screen,
          hasRegion: false,
          onSourceChanged: (_) {},
          onModeChanged: (_) {},
          onRegionChanged: (_) {},
          onSettings: () => showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('설정'),
              content: const Text('번역 설정은 메인 화면에서 변경할 수 있어요.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('확인'),
                ),
              ],
            ),
          ),
          onStart: () {},
          onCancel: () => _controller.command('windowClosed'),
          errorNotice: _controller.errorCode != null
              ? Text('제어 요청을 처리하지 못했어요. (${_controller.errorCode})')
              : notice == null
              ? null
              : StatusNotice(notice),
        );
      },
    ),
  );
}
