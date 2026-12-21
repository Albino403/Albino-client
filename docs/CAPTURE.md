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
- 창 위치는 보이지 않는 크기 조절 테두리를 뺀 `DWMWA_EXTENDED_FRAME_BOUNDS` 기준이다.
- 핸들은 창이 닫히면 무효가 되므로 저장해서 다시 쓰지 않는다.
