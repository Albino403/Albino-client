# 화면 캡처

파트 A(캡처·분석 파이프라인)의 네이티브 계약과 제약을 기록한다.

## 캡처 대상 목록 (CAP-02)

`capture.listTargets`는 인자 없이 호출하며 모니터와 창 목록을 반환한다.

| 필드 | 형식 | 설명 |
| --- | --- | --- |
| `kind` | String | `window` 또는 `monitor` |
| `handle` | int | 창은 HWND, 모니터는 HMONITOR |
| `title` | String | 창 제목 또는 모니터 장치 이름 |
| `x`, `y`, `width`, `height` | int | 가상 화면 기준 물리 픽셀. 보조 모니터에서는 음수 가능 |
| `dpi` | int | 배율 100%는 96, 150%는 144 |
| `isPrimary` | bool | 주 모니터 여부. 창은 항상 `false` |

- 시스템 선택 창(GraphicsCapturePicker)은 HWND를 제공하지 않아 앱에서 목록을 직접 만든다.
- 앱 자신의 창, 도구 창, 숨겨진 창, 최소화된 창은 제외한다.
- 목록의 창 위치는 보이지 않는 크기 조절 테두리를 뺀 `DWMWA_EXTENDED_FRAME_BOUNDS` 기준이다. 아래 프레임의 `targetBounds`와 다르다.
- 핸들은 창이 닫히면 무효가 되므로 저장해서 다시 쓰지 않는다.

## 캡처 세션 (CAP-01, CAP-06, CAP-07, ERR-05)

Windows Graphics Capture를 사용한다. 세션은 동시에 하나만 열린다.

| 메서드 | 인자 | 결과 |
| --- | --- | --- |
| `capture.start` | `kind`, `handle` | 없음. 이전 세션이 있으면 먼저 종료한다 |
| `capture.readFrame` | `afterFrameId`, `region`(선택) | 프레임 또는 `null`(새 프레임 없음) |
| `capture.readGray` | `afterFrameId`, `region`(선택) | 축소한 흑백 이미지 또는 `null`(새 프레임 없음, 읽을 수 없음) |
| `capture.stop` | 없음 | 없음. 세션이 없어도 성공한다 |

프레임은 `frameId`, `imageBytes`(JPEG), `frameWidth`, `frameHeight`, `region`, `targetHandle`, `targetBounds`, `dpi`, `black`, `gray`를 담는다. `black`은 `region`이 모두 검은색인지 나타낸다. 화면 좌표는 `targetBounds`의 원점에 프레임 좌표를 더해 구한다.

`gray`와 `capture.readGray`의 결과는 `region`을 최대 1280×720으로 줄인 흑백 이미지(`width`, `height`, `scale`, `pixels`)다. `scale`은 한 픽셀이 나타내는 원래 픽셀 수다. 글자 추적에만 쓰며 서버로 보내지 않는다. `capture.readGray`는 JPEG를 만들지 않고, 대상이 닫히는 등의 오류를 알리거나 세션을 끝내지 않는다. 그 오류는 `capture.readFrame`이 알린다.

### 좌표 기준

- 창 프레임은 제목 표시줄과 테두리를 뺀 클라이언트 영역이다. 오버레이가 덮는 영역과 같다.
- `frameWidth`, `frameHeight`는 클라이언트 영역의 물리 픽셀 크기이고 `targetBounds`는 그 화면 위치다. 모니터는 모니터 전체다.
- `region`과 서버의 `bbox`는 이 프레임의 왼쪽 위가 원점이다. 제목 표시줄의 글자는 번역하지 않는다.
- 최대화한 창은 캡처 이미지의 마지막 몇 줄이 빠질 수 있다. 이때 `region`이 프레임보다 작으며 좌표는 그대로 맞는다.
- 창이 최소화되면 새 프레임이 없는 것으로 처리한다.

표시한 상자와 오버레이 위치를 Windows 11, 150% 배율, 2560×1600 단일 모니터의 시험 창에서 비교했다.
일반, 크기 변경, 이동, 최대화, 복원, 테두리 없음, 전체 화면 크기, 직접 그린 제목 표시줄(일반·최대화)에서 오차는 0픽셀이다.
다른 배율, 다중 모니터, Windows 10, DPI를 인식하지 않는 창과 실제 게임은 미검증이다.

| 오류 코드 | 의미 |
| --- | --- |
| `capture_unsupported` | 이 Windows에서 캡처를 지원하지 않음 |
| `capture_access_denied` | macOS 전용. 화면 녹화 권한이 없음 |
| `capture_target_protected` | 대상 창이 화면 캡처를 막아 둠. 세션은 이미 종료됨 |
| `capture_target_closed` | 대상 창이 닫혔거나 모니터 연결이 끊김. 세션은 이미 종료됨 |
| `capture_region_outside` | 창 크기가 바뀌어 지정 영역이 프레임 밖에 있음 |
| `capture_exclusion_failed` | 모니터 캡처에서 앱 창을 제외하지 못함 |
| `capture_not_started` | 열린 세션 없이 프레임을 요청함 |
| `capture_failed` | Windows API 오류. `details`에 HRESULT가 들어 있음 |

- 화면이 바뀔 때만 `frameId`가 증가한다. 세션이 바뀌어도 값은 다시 쓰이지 않는다.
- 창 캡처에는 다른 창이 들어가지 않으므로 오버레이도 찍히지 않는다.
- 모니터 캡처 중에는 이 프로세스의 보이는 창에 `WDA_EXCLUDEFROMCAPTURE`를 적용하고 종료할 때 되돌린다. Windows 10 2004 이상이 필요하다.
- 프레임은 메모리에서만 다루며 파일이나 로그로 남기지 않는다.
- 보호된 영상은 검은 화면으로 캡처되며 우회하지 않는다.

### 지원하지 않는 화면 (ERR-07)

감지해서 알리기만 하고 보호를 우회하지 않는다.

| 상황 | 감지 | 동작 |
| --- | --- | --- |
| 캡처를 막은 창 | `GetWindowDisplayAffinity` | `capture_target_protected`로 시작하지 않거나 진행 중인 번역을 끝낸다 |
| 독점 전체 화면 | 대상이 맨 앞일 때 `SHQueryUserNotificationState` | 번역은 유지하고 창 모드를 안내한다. 대상이 다시 앞에 올 때까지 안내를 유지한다 |
| 계속 검은 화면 | `black` 프레임이 5초 이상 이어짐 | 서버로 보내지 않고 안내한다. 화면이 돌아오면 번역을 이어간다 |

- 브라우저처럼 영상 부분만 검은 창은 감지하지 못한다. 영상만 번역 영역으로 지정하면 감지한다.
- 보호되지 않은 화면도 5초 이상 검으면 안내가 나온다.
- Windows가 전체 화면을 최적화한 게임은 번역이 보여도 독점 전체 화면으로 보고될 수 있다.

macOS의 차이는 `docs/MACOS.md`의 화면 캡처를 따른다.
