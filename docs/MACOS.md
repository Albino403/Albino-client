# macOS

## 실행

macOS 13 이상과 Xcode가 필요하다. Dart 패키지나 CocoaPods는 쓰지 않는다.

```bash
fvm flutter run -d macos --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

네이티브 코드의 단위 테스트는 앱을 한 번 빌드한 뒤 실행한다.

```bash
fvm flutter build macos --debug
cd macos && xcodebuild test -workspace Runner.xcworkspace -scheme Runner -destination platform=macOS
```

## 구조

- 채널은 Windows와 같은 `albino/native`다. 메서드 이름, 인자, 오류 코드도 같으므로 Dart 코드는
  운영체제를 구분하지 않는다. 문구처럼 달라야 하는 것은 `PlatformText`만 쓴다.
- `NativeChannel.swift`는 메서드 이름의 앞부분으로 기능을 고르기만 한다.
- 기능은 `NativeHandler`를 구현한 `*Handler.swift`가 맡는다. 응답은 메인 스레드에서 한 번만 하고,
  앱이 끝날 때 `close()`에서 자원을 해제한다.
- 새 Swift 파일은 Xcode 프로젝트의 `Runner` 대상에 추가해야 빌드된다.

| 기능 | 파일 | Windows와의 차이 |
| --- | --- | --- |
| 앱 정보 | `PlatformHandler.swift` | `operatingSystem`이 `macos` |
| 서버 토큰 | `ServerTokenHandler.swift` | 로그인 키체인에 서버마다 따로 저장 |
| 화면 캡처 | `CaptureHandler.swift`, `CaptureSession.swift`, `CapturedPixels.swift`, `ScreenGeometry.swift` | 아래 화면 캡처 |
| 오버레이 | `OverlayHandler.swift`, `OverlayRenderer.swift`, `ClickThroughPanel.swift` | 아래 오버레이 |
| 영상 자막 | `CaptionHandler.swift`, `ClickThroughPanel.swift` | 크기와 위치 계산을 포인트로 함 |
| 소리 캡처 | `AudioHandler.swift`, `AudioSession.swift`, `SoundRecorder.swift` | 아래 소리 |
| 음성 읽기 | `SpeechHandler.swift`, `NaturalVoice.swift`, `SpeechSynthesizer.mm` | 아래 소리 |
| 전역 단축키 | `HotkeyHandler.swift` | Alt는 Option, Ctrl은 Control, Win은 Command로 등록 |
| 제어 창 | `ControlWindowHandler.swift` | 초점을 받지 않는 `NSPanel`에서 `controlMain`을 실행 |

## 저장 위치

설정, 기록, 용어 사전은 `~/Library/Application Support/Albino`에 둔다.

## 화면 캡처

ScreenCaptureKit을 쓴다. 메서드와 결과는 `docs/CAPTURE.md`와 같고 다음이 다르다.

- 화면 녹화 권한이 필요하다. 대상 목록을 처음 열 때 macOS가 묻는다. 권한이 없으면
  `capture_access_denied`로 끝나고 설정 위치를 안내한다. 권한을 켠 뒤 앱을 다시 실행해야 적용된다.
- 다른 프로그램의 클라이언트 영역을 알 방법이 없어 **제목 표시줄을 포함한 창 전체**를 캡처한다. 제목
  표시줄의 글자를 번역하지 않으려면 번역 영역을 지정한다.
- `handle`은 창 번호다. 모니터는 창 번호와 겹치지 않게 디스플레이 번호에 `2^32`를 더한다.
- 좌표는 대상이 있는 화면의 물리 픽셀이다. 배율이 다른 모니터가 섞이면 모니터 원점에 가장 큰 배율을 곱해
  서로 겹치지 않게 한다. 두 모니터에 걸친 창은 더 많이 걸친 쪽의 배율을 쓴다.
- 모니터 캡처에서는 `SCContentFilter`로 알비노 앱 전체를 뺀다.
- 다른 Space에 있거나 가린(⌘H) 창은 최소화한 창처럼 새 프레임이 없는 것으로 처리한다.
- 창이 `sharingType`으로 캡처를 막으면 `capture_target_protected`로 알리고 우회하지 않는다.
- 모니터가 절전에 들어가도 연결된 것으로 본다.

## 오버레이

클릭을 통과시키고 초점을 받지 않는 `NSPanel`에 그린다. 상태와 그리기 규칙은 Windows와 같고 다음이 다르다.

- 250ms마다 창 목록으로 대상의 위치를 확인한다. 이 확인에는 화면 녹화 권한이 필요 없다.
- 대상이 맨 앞 프로그램의 창이고, 같은 프로그램의 다른 창이 대상의 4분의 1 넘게 가리지 않을 때만
  표시한다. 제목 표시줄까지 창 전체를 덮으며 캡처한 영역과 같다.
- 최소화, 숨김(⌘H), 다른 Space로 이동을 구분할 방법이 없어 모두 최소화로 알린다.
- 글자 크기 한도(8~32)는 포인트 기준이다. Retina 화면에서는 두 배의 픽셀로 그린다.
- `exclusiveFullscreen`은 항상 `false`다. macOS는 전체 화면 프로그램 위에도 창을 표시할 수 있다.

## 소리

- 소리 자막은 ScreenCaptureKit으로 다른 프로그램의 소리를 받는다. 화면 녹화 권한이 함께 필요하며 없으면
  `capture_access_denied`로 끝난다. 알비노가 읽어 주는 음성은 자막에 들어가지 않는다.
- 번역 음성은 macOS에 설치된 한국어 음성으로 읽는다. 사용자가 고음질 음성을 추가했으면 그것을 쓴다.
- AI 음성은 `docs/SPEECH.md`의 모델 폴더를 `SPEECH_MODEL_DIR`로 넘기면 쓴다. 모델이 없거나 동작하지 않으면
  읽지 못한 부분부터 macOS 음성으로 읽는다.
- `macos/onnxruntime/onnxruntime.sh`가 빌드할 때 ONNX Runtime 공식 배포본(43MB)을 한 번 받아 해시를 확인하고
  앱에 넣는다. 처음 빌드에는 인터넷이 필요하다. Windows의 1.32.0에는 Intel Mac용이 없어, Intel을 지원하는
  마지막 버전인 1.23.2를 쓴다. 이 버전은 macOS 13.4 이상을 대상으로 하므로 그 전 버전에서는 macOS 음성만
  동작할 수 있다. 앱 크기는 약 75MB 늘어난다.
- 5초 안에 재생이 시작되지 않으면 `speech_failed`로 끝난다.

## 방송

메서드, 오류 코드, 재연결 규칙은 `docs/BROADCAST.md`와 같다. FFmpeg 대신 macOS 기본 기능만 쓴다.

| 파일 | 책임 |
| --- | --- |
| `StreamHandler.swift` | `stream.*` 메서드, 인자 검사, 세션 소유 |
| `StreamSession.swift` | 화면·소리 장치를 열고 대상이 닫히거나 바뀌는지 확인 |
| `StreamPipeline.swift` | 정해진 fps로 합성, 인코딩, 전송. 화면과 소리의 출처는 모름 |
| `StreamCompositor.swift` | Core Image로 송출 해상도에 맞추고 자막을 그림 |
| `StreamAudio.swift` | 컴퓨터 소리와 마이크를 48kHz 스테레오 시간축에 놓음 |
| `StreamEncoder.swift` | VideoToolbox H.264와 AudioToolbox AAC |
| `StreamOutput.swift` | 전송 순서, 재연결, 통계 |
| `RtmpClient.swift`, `RtmpMessages.swift` | RTMP(S) 연결 하나와 메시지 형식 |

- 외부 라이브러리를 피하려고 RTMP를 직접 구현했다. 송출에 필요한 명령만 있고 받기(재생)는 없다.
  RTMPS는 Network.framework의 TLS와 기본 인증서 검사를 쓴다.
- 창은 제목 표시줄을 포함해 보낸다. 창의 크기가 바뀌면 새 크기의 첫 화면이 올 때까지 마지막 화면을 보낸다.
- 마이크는 한 채널로 받아 양쪽에 넣는다. 처음 켤 때 macOS가 권한을 묻고, 허용하지 않으면 목소리 없이 방송한다.
- 방송하는 동안 컴퓨터가 잠들지 않게 한다. 모니터 절전은 막지 않는다.
- `stream.info`와 `stream_unavailable`은 FFmpeg에 관한 것이라 없다.
- 화면 녹화 권한이 없으면 `capture_access_denied`로 끝난다.
- 주소와 스트림 키는 로그에 남기지 않는다.

Core i7-4770HQ(macOS 26)에서 로컬 모의 서버로 15초씩 보냈다. 화면은 만들어 낸 그림이라 실제 화면
캡처의 부담은 들어 있지 않다. CPU는 1코어를 1.0으로 적는다.

| 조건 | fps | 놓친 화면 | CPU |
| --- | --- | --- | --- |
| 1080p30 | 30 | 0 | 0.10 |
| 1080p60 | 60 | 0 | 0.17 |

유튜브·치지직 실제 송출, RTMPS, 마이크, Apple Silicon은 아직 확인하지 않았다.

## 수동 확인

자동 테스트는 화면 녹화 권한 없이 돈다. 권한이 필요한 것은 `docs/HARNESS.md`의 macOS 목록으로 확인한다.

## 앱 설정

- App Sandbox는 끈다. 다른 프로그램의 창을 찾아 따라가고, 사용자가 지정한 음성 모델 폴더를 읽어야
  하기 때문이다. 그래서 Mac App Store에는 올릴 수 없고 서명과 공증을 거쳐 직접 배포해야 한다.
- 지금은 서명하지 않은(ad-hoc) 빌드다. 다시 빌드하면 macOS가 다른 앱으로 보고 키체인 접근이나 화면
  녹화 권한을 다시 물을 수 있다.
