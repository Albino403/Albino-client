# 파트 B 진행 보고

## 상태

| 단계 | 구현 | 검증 |
| --- | --- | --- |
| 준비 | develop, 기존 변경, Issue·PR 확인 | 작업 시작 시 변경 없음 |
| 1 대상 창 추적 | HWND 연결, 클라이언트 위치·크기, 종료 정리 | PR #21, 외부 Chrome 표시·종료 확인 |
| 2 DPI·모니터 | PerMonitorV2 물리 픽셀, 음수 원점, 좌표 투영 | 100/125/150% 수치 테스트 통과, 실측 미검증 |
| 3 표시 상태 | 최소화·비활성 숨김, 복원, 사용자 숨김 유지 | 실제 창 전환·입력 통과 반복 미검증 |
| 4 Mock 계약 | 프레임·박스 검증, 좌표 변환, 순서 검사 | Dart 테스트 통과 |
| 5 렌더링 | Win32 배경·글꼴·줄바꿈·클리핑, 메모리 DC | Windows 빌드 통과, 화면 품질·깜빡임 미검증 |
| 6 세션 | 시작·정지·재개·종료, 원본·표시 제어 | 상태·오류 테스트 통과 |
| 7 단축키 | RegisterHotKey, 충돌 시 해제, 종료 시 해제 | Dart 모의 등록 테스트 통과, 실제 키·충돌 미검증 |
| 8 플로팅 제어 | 별도 Win32 도구 창과 세션 명령 연결 | 앱 표시 요청·종료 확인, 별도 창 클릭·포커스 미검증 |
| 9 통합 경계 | 명령 스트림, Mock 없는 시작, 프레임 수신 | 계약 테스트 통과, 실제 파트 A 연결 미검증 |

## 변경 파일

- 문서 `docs/OVERLAY_TRACKING.md`, `docs/PART_B_INTEGRATION.md`, `docs/PART_B_PROGRESS.md`
- 공통 경계 `lib/core/platform/native_channel.dart`
- `lib/features/overlay/`의 `overlay_controller.dart`, `overlay_poc_screen.dart`,
  `overlay_frame_sender.dart`, `translation_frame.dart`, `translation_session.dart`,
  `translation_controls.dart`, `control_shortcuts.dart`, `floating_controls.dart`
- `test/features/overlay/`의 `overlay_controller_test.dart`, `overlay_frame_sender_test.dart`,
  `translation_frame_test.dart`, `translation_session_test.dart`, `control_shortcuts_test.dart`,
  `floating_controls_test.dart`
- `windows/runner/`의 `CMakeLists.txt`, `flutter_window.cpp`, `native_channel.cpp/.h`,
  `overlay_handler.cpp/.h`, `overlay_renderer.cpp/.h`, `hotkey_handler.cpp/.h`,
  `control_window.cpp/.h`

## 구조와 선택 이유

- 기존 `albino/native` 채널과 `OverlayHandler`를 재사용한다. Win32 창과
  RegisterHotKey를 사용해 추가 Flutter 플러그인 없이 창 수명과 입력 정책을 관리한다.
- 클라이언트 영역은 물리 픽셀로 취급한다. 캡처 이미지 크기와 클라이언트 크기의
  비율만 적용하며 화면 원점은 화면 좌표가 필요한 경우에만 더한다.
- 네이티브 렌더러가 최신 프레임을 소유한다. 메모리 DC에 그린 뒤 복사해 중간 그리기를
  줄이고 GDI 객체를 해제한다. 색상 키 투명 방식이므로 고품질 알파 합성은 추후 검토한다.
- Dart 세션은 제어 상태와 프레임 순서를 관리한다. 임시 Flutter 화면과 별도 Win32
  제어 창은 같은 명령을 사용한다. 제어 창은 비활성 표시를 요청하도록 구성했다.

## 자동 검증

Flutter 3.41.7, Dart 3.11.5에서 최종 통합 브랜치로 실행했다.

| 명령 | 결과 |
| --- | --- |
| `flutter pub get` | 통과 |
| `dart format --output=none --set-exit-if-changed .` | 통과, 변경 0 |
| `flutter analyze` | 통과, 이슈 0 |
| `flutter test` | 24개 통과 |
| `flutter build windows` | Release 성공 |

초기 빌드에서 MSVC 변수 가림과 Windows 매크로 이름 충돌이 발생했다. 변수명을
수정한 뒤 빌드를 재실행해 통과했다. Flutter 테스트는 실제 Win32 입력과 모니터를
검증하지 않는다. 쌓은 PR은 CI가 실행되지 않았다. 기존 CI는 main/develop 대상이다.

## 수동 확인과 한계

- PR #21 작업 당시 외부 Chrome 위 표시와 추적 종료 후 숨김을 확인했다.
- 이번 작업에서 Release 앱 실행, 플로팅 표시 요청에 따른 UI 상태 변경, 앱 종료를
  확인했다. 창 목록에서 별도 도구 창을 식별하지 못해 실제 제어 창 클릭과 표시 품질은
  확인하지 못했다. 추가 수동 확인은 사용자 입력이 감지되어 중단했다.
- 창 이동·크기 변경, 최소화·복원, 대상 종료, 클릭·스크롤·키보드 통과와 포커스,
  실제 단축키와 충돌, 반복 생성·종료 및 장시간 자원 사용은 미검증이다.
- 실제 100/125/150% 배율과 다중 모니터 이동은 미검증이다. 수치 테스트는 변환 공식만 확인한다.
- 가림은 전면 창의 root owner를 기준으로 판단한다. 부분 가림, 다른 최상위 창,
  가상 데스크톱의 정확한 가시성은 판정하지 않는다. 독점 전체 화면·보호 콘텐츠는 지원하지 않는다.
- 처리 중 들어온 프레임은 버린다. 색상 키와 글꼴 렌더링의 품질, 오래된 HWND 재사용,
  고빈도 프레임의 성능은 추가 검증이 필요하다.

## 실행 및 아침 확인

```powershell
fvm flutter pub get
fvm flutter run -d windows
fvm dart format --output=none --set-exit-if-changed .
fvm flutter analyze
fvm flutter test
fvm flutter build windows
```

1. 일반 창을 활성화하고 `전면 창 지정 (3초 후)`로 연결한다. 추적 시작 후 대상 창을
   다시 활성화한다. 창 이동·크기 변경·최소화·복원·종료를 확인한다.
2. 번역 시작으로 두 문구와 배경을 확인한다. 입력 통과, 스크롤, 키보드 포커스를 확인한다.
3. 플로팅 창과 Ctrl+Alt+P/O/H/Q를 확인한다. 다른 앱과 충돌하는 조합은 등록 실패가
   표시되는지 확인한다. 원본 보기와 직접 숨김은 복원 뒤에도 유지되는지 확인한다.
4. 100/125/150% 모니터 및 음수 좌표에서 위치를 비교한다. 반복 실행 전후 GDI·USER·
   핸들·메모리 추이를 측정한다.
5. 앱 종료 후 오버레이·제어 창이 남지 않는지 확인한다.

## PR 순서와 커밋

| PR | 범위 | 커밋 |
| --- | --- | --- |
| #21 | 대상 창 추적·DPI | `73b6fe2` |
| #23 | Mock 모델·좌표 | `6983602` |
| #24 | 네이티브 렌더링 | `505fc23` |
| #25 | 세션 제어 | `5114989` |
| #26 | 전역 단축키 | `bdbd6aa` |
| #27 | 플로팅 제어 | `3ba576c` |
| #28 | 파트 A 연결 경계 | `2f9c6b0` |

PR은 앞 브랜치에 의존한다. #21부터 순서대로 검토하고, 앞 PR이 develop에 들어간 뒤
다음 PR의 base를 develop으로 변경해 diff와 CI를 확인한다. retarget 전에는 앞 브랜치를
삭제하지 않는다. squash 병합 시 이전 커밋이 diff에 다시 나타날 수 있어 이력을 확인한다.
권장 커밋 형식은 `✨ feat: ...`, 문서는 `📝 docs: document part B progress`다.
머지는 수행하지 않았다.

## 합의 및 후속 작업

- 파트 A와 HWND 전달 시점·수명, 캡처 해상도·크롭·좌표 기준, frameId 생성과 초기화,
  전달 주기, 시작·일시정지·재개·종료 명령과 오류·재시도 책임을 합의한다.
- 백엔드와 번역 항목·신뢰도·오류 계약을 확정한다. 현재 형식은 임시 계약이다.
- 캡처 시 오버레이 재인식 방지 방법과 Windows 지원 범위를 파트 A와 검증한다.
- 디자인 확정 후 임시 화면과 제어 UI를 교체한다. 실제 OCR·캡처·API 연결, 다중 모니터
  실측, 성능·자원 검증은 남아 있다.

## 최종 점검 기록

위 PR의 원격 상태를 확인한 뒤 별도 작업 공간에서 점검했다. 아래 결과는 수정본의 로컬 검증 기준이다.

- #21/#25/#28 관련 대상 종료 시 세션 종료를 연결하고, 프레임 전송 중 들어온
  제어 명령을 순서대로 처리한다. 네이티브 오류 시 상위 세션에 종료를 한 번 전달한다.
- #26 관련 네이티브 이벤트 수신을 `NativeChannel` 경계로 이동했다.
- 최종 로컬 수정에서 format, analyze, 테스트 29개, Windows Release 빌드가 통과했다.
- Windows에서 메모장 최대화 후 오버레이 크기 변경과 두 Mock 문구 표시를 확인했다.
  화면 입력 도구가 사용자 입력을 감지해 추가 조작을 중단했다. 클릭·스크롤 통과,
  최소화·복원·종료, 실제 단축키·충돌, 자원 누수 및 다중 DPI는 미검증이다.
- GitHub에서 #21의 Windows CI는 성공했다. #23~#29는 선행 기능 브랜치를 대상으로 하여
  검사 결과가 없다. 모든 PR은 조회 시 `MERGEABLE/CLEAN`이었으나 최종 병합 승인을 뜻하지 않는다.
- develop 보호 규칙의 필수 승인 수는 조회 시 0명이었다. 저장소 규약의 1명 리뷰를
  별도로 확인하고, 보호 규칙 변경이 필요하면 담당자 승인을 받는다.
