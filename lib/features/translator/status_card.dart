import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/core/platform/platform_text.dart';
import 'package:albino_client/core/theme/app_radius.dart';
import 'package:albino_client/features/capture/data/capture_session.dart';
import 'package:albino_client/features/overlay/unsupported_screen.dart';
import 'package:albino_client/features/translator/windows_panels.dart';
import 'package:flutter/material.dart';

enum StatusTone { warning, error, progress }

/// What the primary button of a status card does.
enum StatusAction { chooseTarget, chooseRegion, openSettings, retry, none }

typedef StatusInfo = ({
  String badge,
  StatusTone tone,
  String title,
  String first,
  String second,
  String label,
  StatusAction action,
});

/// The notice frames of the Figma WD-G section.
abstract final class StatusInfos {
  static const StatusInfo targetClosed = (
    badge: '창 종료',
    tone: StatusTone.warning,
    title: '대상 창이 종료됐어요',
    first: '번역하던 창이나 모니터를 더 이상 찾을 수 없어요.',
    second: '다른 창을 선택하면 번역을 다시 시작할 수 있어요.',
    label: '대상 다시 선택',
    action: StatusAction.chooseTarget,
  );
  static const StatusInfo accessDenied = (
    badge: '접근 거부',
    tone: StatusTone.warning,
    title: '화면 캡처가 허용되지 않았어요',
    first: '선택한 창의 화면에 접근하지 못했어요.',
    second: '창 선택 창을 다시 열어 대상을 선택해 주세요.',
    label: '창 선택 다시 열기',
    action: StatusAction.chooseTarget,
  );
  static const StatusInfo recordingDenied = (
    badge: '권한 필요',
    tone: StatusTone.warning,
    title: '화면 녹화를 허용해 주세요',
    first: '화면의 글자를 읽으려면 macOS의 화면 녹화 권한이 필요해요.',
    second: PlatformText.macCapturePermission,
    label: '창 선택 다시 열기',
    action: StatusAction.chooseTarget,
  );
  static const StatusInfo unsupported = (
    badge: '지원 제한',
    tone: StatusTone.warning,
    title: '이 창은 현재 지원하지 않아요',
    first: '보호된 영상이나 일부 전체 화면은 처리할 수 없어요.',
    second: '지원되는 일반 창이나 창 모드를 선택해 주세요.',
    label: '다른 창 선택',
    action: StatusAction.chooseTarget,
  );
  static const StatusInfo noText = (
    badge: '문자 인식 없음',
    tone: StatusTone.warning,
    title: '읽을 수 있는 글자가 없어요',
    first: '화면에서 번역할 글자를 찾지 못했어요.',
    second: '대상 화면과 번역 영역을 확인한 뒤 다시 시도하세요.',
    label: '영역 다시 지정',
    action: StatusAction.chooseRegion,
  );
  static const StatusInfo serverFailed = (
    badge: '연결 실패',
    tone: StatusTone.error,
    title: '번역 서버에 연결하지 못했어요',
    first: '번역 결과를 받아오지 못했어요.',
    second: '인터넷 연결을 확인하고 다시 시도해 주세요.',
    label: '다시 시도',
    action: StatusAction.retry,
  );
  static const StatusInfo retrying = (
    badge: '재시도',
    tone: StatusTone.progress,
    title: '번역을 다시 요청하고 있어요',
    first: '선택한 창은 그대로 유지됩니다.',
    second: '요청이 끝나면 번역 결과를 다시 표시해요.',
    label: '재시도 중',
    action: StatusAction.none,
  );
  static const StatusInfo minimized = (
    badge: '표시 대기',
    tone: StatusTone.warning,
    title: '대상 창이 최소화됐어요',
    first: '번역 레이어를 잠시 숨겼어요.',
    second: '대상 창을 복원하면 표시를 다시 이어갑니다.',
    label: '대상 다시 선택',
    action: StatusAction.chooseTarget,
  );

  static const StatusInfo exclusiveFullscreen = (
    badge: '지원 제한',
    tone: StatusTone.warning,
    title: '전체 화면에서는 번역이 안 보일 수 있어요',
    first: '대상 프로그램이 화면을 독점하고 있어요.',
    second: '번역이 안 보이면 창 모드로 바꿔 주세요.',
    label: '확인',
    action: StatusAction.none,
  );
  static const StatusInfo blackScreen = (
    badge: '지원 제한',
    tone: StatusTone.warning,
    title: '화면이 계속 검게 보여요',
    first: '보호된 영상일 수 있어요. 보호된 영상은 번역할 수 없어요.',
    second: '화면이 다시 보이면 번역을 이어갑니다.',
    label: '확인',
    action: StatusAction.none,
  );

  static const StatusInfo regionOutside = (
    badge: '영역 벗어남',
    tone: StatusTone.warning,
    title: '번역 영역을 다시 지정해 주세요',
    first: '창 크기가 바뀌어 지정한 영역을 벗어났어요.',
    second: '영역을 다시 지정하면 번역을 이어갈 수 있어요.',
    label: '영역 다시 지정',
    action: StatusAction.chooseRegion,
  );
  static StatusInfo get captureUnsupported => (
    badge: '지원 제한',
    tone: StatusTone.warning,
    title: '이 PC에서는 화면을 캡처할 수 없어요',
    first: '이 ${PlatformText.system} 버전은 화면 캡처를 지원하지 않아요.',
    second: '운영체제를 업데이트한 뒤 다시 실행해 주세요.',
    label: '확인',
    action: StatusAction.none,
  );
  static StatusInfo get monitorUnsupported => (
    badge: '지원 제한',
    tone: StatusTone.warning,
    title: '모니터 전체는 번역할 수 없어요',
    first: '이 ${PlatformText.system}에서는 알비노 창을 캡처에서 뺄 수 없어요.',
    second: '모니터 대신 번역할 창을 선택해 주세요.',
    label: '창 선택',
    action: StatusAction.chooseTarget,
  );
  static const StatusInfo serverNotConfigured = (
    badge: '설정 필요',
    tone: StatusTone.error,
    title: '서버 주소가 설정되지 않았어요',
    first: '번역 서버 주소 없이 실행했어요.',
    second: '앱 폴더의 server.txt에 주소를 적고 다시 실행해 주세요.',
    label: '확인',
    action: StatusAction.none,
  );
  static const StatusInfo unauthorized = (
    badge: '토큰 확인',
    tone: StatusTone.error,
    title: '서버 접속 토큰을 확인해 주세요',
    first: '접속 토큰이 없거나 서버의 토큰과 달라요.',
    second: '설정의 번역 서버에서 토큰을 저장한 뒤 다시 시도해 주세요.',
    label: '설정 열기',
    action: StatusAction.openSettings,
  );
  static const StatusInfo rateLimited = (
    badge: '요청 제한',
    tone: StatusTone.warning,
    title: '요청이 많아 번역을 멈췄어요',
    first: '짧은 시간에 번역 요청이 많았어요.',
    second: '잠시 후 다시 시도해 주세요.',
    label: '다시 시도',
    action: StatusAction.retry,
  );
  static const StatusInfo translationFailed = (
    badge: '번역 실패',
    tone: StatusTone.error,
    title: '번역하지 못했어요',
    first: '번역 서버가 요청을 처리하지 못했어요.',
    second: '잠시 후 다시 시도해 주세요.',
    label: '다시 시도',
    action: StatusAction.retry,
  );

  /// The notice for a running translation that may show nothing or is out of
  /// date, or null.
  static StatusInfo? forRunning({
    required bool minimized,
    required UnsupportedScreen? unsupported,
    required bool retrying,
  }) => switch (unsupported) {
    // Leaving an exclusive full screen also minimizes the window.
    UnsupportedScreen.exclusiveFullscreen => exclusiveFullscreen,
    _ when minimized => StatusInfos.minimized,
    UnsupportedScreen.black => blackScreen,
    null => retrying ? StatusInfos.retrying : null,
  };

  /// The badge that replaces "번역 중" while [info] of [forRunning] is shown.
  static String? waitingLabel(StatusInfo? info) => switch (info) {
    null => null,
    StatusInfos.retrying => StatusInfos.retrying.label,
    _ => '표시 대기',
  };

  /// The notice for an error code that stopped the session. [fromServer] is
  /// true when the code came from the translation server or its client.
  static StatusInfo forError(String? code, {bool fromServer = false}) =>
      switch (code) {
        ApiErrorCode.notConfigured => serverNotConfigured,
        ApiErrorCode.network || ApiErrorCode.timeout => serverFailed,
        ApiErrorCode.unauthorized => unauthorized,
        ApiErrorCode.rateLimited => rateLimited,
        _ when fromServer => translationFailed,
        'target_closed' || CaptureErrorCode.targetClosed => targetClosed,
        CaptureErrorCode.regionOutside => regionOutside,
        CaptureErrorCode.unsupported => captureUnsupported,
        CaptureErrorCode.exclusionFailed => monitorUnsupported,
        CaptureErrorCode.accessDenied => recordingDenied,
        'access_denied' || 'capture_failed' => accessDenied,
        CaptureErrorCode.targetProtected || 'invalid_target' => unsupported,
        _ => (
          badge: '연결 오류',
          tone: StatusTone.error,
          title: '오버레이를 연결하지 못했어요',
          first: '${PlatformText.system} 연결 상태를 확인한 뒤 다시 시도하세요.',
          second: '오류 코드 ${code ?? '알 수 없음'}',
          label: '다시 시도',
          action: StatusAction.retry,
        ),
      };
}

class StatusCard extends StatelessWidget {
  const StatusCard({
    required this.info,
    required this.onClose,
    required this.onAction,
    this.note,
    super.key,
  });

  final StatusInfo info;
  final VoidCallback onClose;
  final VoidCallback? onAction;

  /// Marks a card that does not report a real failure.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final badge = note == null ? info.badge : '${info.badge} · $note';
    return WindowsFrame(
      header: Container(
        height: 52,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: const Text('알비노', style: TextStyle(fontSize: 15)),
      ),
      body: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 167),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              switch (info.tone) {
                StatusTone.warning => WindowsBadge.warning(badge),
                StatusTone.error => WindowsBadge(
                  badge,
                  color: WindowsColors.danger,
                  background: WindowsColors.dangerSoft,
                ),
                StatusTone.progress => WindowsBadge(badge),
              },
              const SizedBox(height: 10),
              Text(
                info.title,
                style: const TextStyle(fontSize: 18, height: 1.45),
              ),
              const SizedBox(height: 12),
              for (final line in [info.first, info.second])
                Text(
                  line,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 25 / 11,
                    color: WindowsColors.muted,
                  ),
                ),
            ],
          ),
        ),
      ),
      footer: Padding(
        padding: const EdgeInsets.fromLTRB(20, 15, 20, 18),
        child: Row(
          children: [
            WindowsButton('닫기', width: 86, onPressed: onClose),
            const SizedBox(width: 10),
            Expanded(
              child: WindowsButton(
                info.label,
                key: const ValueKey('status-action'),
                kind: WindowsButtonKind.primary,
                onPressed: onAction,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The inline form of a notice, without a recovery button.
class StatusNotice extends StatelessWidget {
  const StatusNotice(this.info, {super.key});

  final StatusInfo info;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: WindowsColors.warningSoft,
      borderRadius: BorderRadius.circular(AppRadius.medium),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(info.title),
        const SizedBox(height: 4),
        Text(
          '${info.first} ${info.second}',
          style: const TextStyle(fontSize: 12, height: 1.4),
        ),
      ],
    ),
  );
}

/// Reports a session failure and returns the recovery the user picked.
class StatusDialog extends StatelessWidget {
  const StatusDialog({required this.info, super.key});

  final StatusInfo info;

  @override
  Widget build(BuildContext context) => WindowsTheme(
    child: Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          child: StatusCard(
            info: info,
            onClose: () => Navigator.pop(context),
            onAction: () => Navigator.pop(context, info.action),
          ),
        ),
      ),
    ),
  );
}
