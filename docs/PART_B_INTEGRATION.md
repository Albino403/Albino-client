# 파트 A · B 연결 제안

이 문서는 임시 계약이다. 캡처, OCR, 서버 요청은 파트 A가 소유한다.
파트 B는 선택된 창의 추적과 번역 결과 표시를 담당한다.

## 창과 좌표

- 파트 A가 선택한 최상위 HWND를 10진수 또는 `0x` 16진수 문자열로 전달한다.
  `OverlayController.attach(hwnd)` 후 `start()`로 추적하고, 종료 시 `detach()`한다.
- HWND는 창이 재생성되면 무효가 될 수 있다. 재선택과 재연결 정책을 합의한다.
- 현재 `captureInfo.width/height`는 대상 클라이언트 전체에 대응하는 캡처 이미지의
  픽셀 크기다. `bbox`는 이미지 왼쪽 위 기준 픽셀이다. 축별 비율로 클라이언트에
  투영하고, 화면 좌표가 필요할 때만 클라이언트의 물리 화면 원점을 더한다.
- 파트 A의 창 캡처도 클라이언트 영역을 프레임으로 쓴다. `CaptureInfo.frameWidth/frameHeight`를
  `captureInfo.width/height`로, `TranslatedItem.box`를 `bbox`로 그대로 넘긴다. 영역 원점은 이미
  더해져 있으므로 다시 더하지 않는다. 기준은 `docs/CAPTURE.md`의 좌표 기준을 따른다.
- 모니터 전체 캡처는 `overlay.attachMonitor`에 HMONITOR를 정수로 넘긴다. `overlay.attach`에는 창 핸들만 넘긴다.
- Windows는 PerMonitorV2를 사용한다. 물리 픽셀에 DPI를 다시 곱하지 않는다.

## 프레임과 명령

`TranslationFrame.fromMap`은 `frameId`, `captureInfo`, `items`를 받는다.
항목에는 `text`, `translatedText`, `bbox`, `confidence`가 필요하다.
기울어진 글자는 선택 값 `tilt`를 함께 보낸다. `docs/OVERLAY_TRACKING.md`를 따른다.
유효하지 않은 항목은 제외한다. 빈 목록은 기존 표시를 지운다.
네이티브 렌더러는 최대 256개 항목과 항목별 UTF-8 4096바이트를 허용한다.

세션은 `start(useMock: false)`로 시작하고 `acceptFrame`으로 결과를 전달한다.
동일 세션의 ID는 증가해야 한다. 중복·역순 프레임은 무시한다. 다른 명령을 처리하는
동안 들어온 프레임은 가장 최근 것 하나만 보관했다가 이어서 표시한다.
`commands` 스트림은 성공한 시작·일시정지·재개·종료 명령을 전달한다.
방송 스트림이므로 시작 전에 구독하고 종료 시 구독을 해제한다. 이 이벤트 자체는
캡처나 서버 요청을 실행하지 않는다.

## 실제 번역 연결

`LiveTranslation`이 `CaptureSession`, `TranslationController`, `TranslationSession`을 잇는다.

- `start(target)`은 `capture.start`, `overlay.attach`(모니터는 `overlay.attachMonitor`),
  `overlay.start` 순서로 대상을 연결한 뒤 번역을 시작한다.
- 일시정지·재개·종료는 `TranslationSession`에서 하고 번역기는 그 명령을 따른다.
- 종료하거나 실패하면 `capture.stop`과 `overlay.detach`로 해제한다.
- 캡처나 번역이 실패하면 세션이 `error`가 되고 원래 오류 코드가 `errorCode`에 남는다.
  다시 시도하려면 `start`를 다시 부른다.
- 오버레이의 `frameId`는 캡처 ID와 별도로 증가한다. 멈춘 화면은 캡처 ID가 그대로여서,
  실패한 문장을 다시 번역한 결과가 중복으로 무시되기 때문이다.
- 번역문이 256개를 넘으면 앞의 256개만 표시한다.
- 일시정지 중에는 프레임을 읽지 않으므로 대상 창이 닫힌 것은 재개할 때 알 수 있다.

개인 번역 화면의 `TranslatorController`가 이 객체를 소유한다. 화면 흐름은 `docs/TEMPORARY_UI.md`를 따른다.

오버레이 재인식 방지를 위해 Windows의 창 캡처 제외 지원 여부를 검토한다.
지원되지 않는 환경은 별도 확인하며 보호 콘텐츠 제한을 우회하지 않는다.
