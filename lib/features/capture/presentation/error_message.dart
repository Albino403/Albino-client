import 'package:albino_client/core/errors/app_exception.dart';
import 'package:albino_client/core/network/api_exception.dart';
import 'package:albino_client/core/platform/platform_text.dart';
import 'package:albino_client/features/captions/data/system_audio_source.dart';
import 'package:albino_client/features/capture/data/capture_session.dart';

/// 내부 오류 메시지를 그대로 보여주지 않고 사용자가 할 수 있는 일을 안내한다.
String errorMessageFor(AppException error) {
  return switch (error.code) {
    CaptureErrorCode.targetClosed => '선택한 창이 닫혔어요. 번역할 화면을 다시 선택해 주세요.',
    CaptureErrorCode.accessDenied =>
      '화면 녹화가 허용되지 않았어요. ${PlatformText.macCapturePermission}',
    CaptureErrorCode.unsupported =>
      '이 ${PlatformText.system} 버전에서는 화면을 캡처할 수 없어요.',
    CaptureErrorCode.regionOutside =>
      '창 크기가 바뀌어 지정한 영역을 벗어났어요. 영역을 다시 지정해 주세요.',
    CaptureErrorCode.exclusionFailed =>
      '번역 창을 캡처에서 제외하지 못했어요. 화면 전체 대신 창을 선택해 주세요.',
    AudioErrorCode.unsupported ||
    AudioErrorCode.deviceLost ||
    AudioErrorCode.failed => '소리를 가져올 수 없어요. 소리 출력 장치를 확인해 주세요.',
    ApiErrorCode.notConfigured =>
      '서버 주소가 설정되지 않았어요. 앱 폴더의 server.txt에 주소를 적고 다시 실행해 주세요.',
    ApiErrorCode.network => '서버에 연결할 수 없어요. 서버가 켜져 있는지와 네트워크 연결을 확인해 주세요.',
    ApiErrorCode.timeout => '서버 응답이 늦어지고 있어요. 잠시 후 다시 시도해 주세요.',
    ApiErrorCode.unauthorized =>
      '서버 접속 토큰이 없거나 맞지 않아요. 설정의 번역 서버에서 토큰을 확인해 주세요.',
    ApiErrorCode.rateLimited => '요청이 많아 잠시 번역을 멈췄어요. 잠시 후 다시 시도해 주세요.',
    _ when error is ApiException => '번역하지 못했어요. 잠시 후 다시 시도해 주세요.',
    _ => '화면을 캡처하지 못했어요. 다른 화면을 선택해 주세요.',
  };
}
