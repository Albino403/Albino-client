# 파트 B 투명 오버레이 PoC

일반 Windows 데스크톱에서 `오버레이 생성 → 표시 → 숨김 → 종료`로 실행한다.
생성은 숨겨진 창을 준비하며 표시는 다시 생성하지 않는다. 생성/종료는 반복 호출 가능하다.
생성 전 표시/숨김은 `overlay_not_created` 오류를 반환한다.

## 구현 선택

Flutter 다중 창/창 관리 플러그인은 추가 의존성과 엔진 수명주기 관리가 필요하다.
고정 텍스트 검증에 필요한 Win32 창을 기존 runner UI 스레드에서 직접 관리한다.
별도 패키지는 추가하지 않았다.

- `WS_POPUP`: 제목 표시줄/테두리 제거
- `WS_EX_LAYERED` + 색상 키: 배경 투명
- `WS_EX_TRANSPARENT`: layered 창 전체 입력 통과
- `WS_EX_NOACTIVATE`, `SWP_NOACTIVATE`: 비활성 표시
- `WS_EX_TOPMOST`, `HWND_TOPMOST`: topmost 창 그룹
- `WS_EX_TOOLWINDOW`: 작업 표시줄/Alt-Tab에서 제외

색상 키 PoC라 글꼴의 가장자리는 안티앨리어싱하지 않는다. 제품 단계의
고품질 알파 합성은 별도 검토가 필요하다. 흰색 텍스트는 흰 배경에서 식별하기 어렵다.

## 통신과 소유권

`OverlayPocScreen → OverlayController → NativeChannel(albino/native)`
`→ native_channel.cpp → OverlayHandler`

메서드: `overlay.create`, `overlay.show`, `overlay.hide`, `overlay.close`.
성공 응답은 null, 실패는 안정적인 오류 코드로 반환한다.
컨트롤러는 중복 동시 호출을 막고 NativePlatformException을 상태로 표시한다.
네이티브 채널 소유자가 파괴될 때 OverlayHandler가 창을 파괴한다.
화면 위젯 수명과 앱/네이티브 창 수명은 다르므로 위젯 dispose에서 종료를 호출하지 않는다.

고정 한국어 네 문구는 native PoC 렌더러에만 있으며 실제 번역 모델이 아니다.
위치 `(100, 100)`, 크기 `480×256`은 임시 데스크톱 좌표다.
원본 앱 프로세스 접근/수정/주입은 없다.

## 실행 및 검증

```powershell
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build windows
flutter run -d windows
```

수동 검증: 메모장 위 배경 투명/한국어 출력, 클릭/스크롤/키보드 입력,
표시/숨김 반복, 생성/종료 반복, 메인 앱 종료 시 창 소멸을 확인한다.
장시간 반복 후 GDI/USER 객체와 메모리 추이를 비교해야 자원 누수를 평가할 수 있다.
자동 Dart 테스트는 네이티브 창의 실제 입력 통과나 GDI 누수를 검증하지 않는다.

독점 전체 화면/안티치트/보호 콘텐츠/보안 데스크톱은 지원 검증 범위 밖이다.
다른 topmost 창보다 항상 위임을 보장하지 않는다.
DPI 보정, 다중 모니터, 대상 창 추적/동기화, OCR/캡처/번역은 후속 범위다.

## 추가 반복 검증

연속 클릭 중 일부 호출은 누락됐고 `overlay_not_created` 응답도 발생했다.
완전한 호출 응답을 확인한 주기는 최소 1회이며 클릭 횟수를 성공 횟수로 계산하지 않는다.
종료 응답은 별도로 확인했다. 긴 반복 시험은 미검증이다.

추가 반복 중 GDI 17, USER 56, 핸들 503, Private bytes 135536640이었다.
종료 후 GDI 17, USER 54, 핸들 504, Private bytes 135127040,
Working set 144113664였다. 창 상태가 달라 비교에 한계가 있다.

## PR #5 최종 검증 결과

Windows Release 실행에서 VS Code를 전면에 두고 오버레이가 그 위에 표시되는 것을 확인했다.
오버레이 영역에 겹친 편집기 위치를 클릭한 뒤 임시 문서에 `Overlay input test 123`을 입력해
표시를 확인했다. 같은 영역의 탐색기에서 스크롤 후 목록 위치 변경을 확인했다.
표시 중 편집기 입력은 유지됐으나 게임이나 다른 권한 수준의 앱은 검증하지 않았다.

생성 → 표시 → 숨김 → 종료의 전체 응답을 한 차례 확인했다.
추가 연속 입력 결과와 측정 한계는 위의 추가 반복 검증을 참고한다.

동일 Release 프로세스에서 반복 전후 자원을 측정했다.

| 지표 | 전 | 후 |
| --- | ---: | ---: |
| GDI 객체 | 17 | 17 |
| USER 객체 | 54 | 54 |
| 핸들 | 502 | 504 |
| Private bytes | 132567040 | 135086080 |
| Working set | 139960320 | 142667776 |

짧은 측정에서 GDI/USER 증가는 없었다. 핸들 2개와 메모리가 증가했으며
이 측정만으로 누수 여부를 확정할 수 없다. 장시간 반복과 안정화 후 추세 확인은 미검증이다.
메모장은 접근성 연결 실패로 입력 검증하지 못했고 VS Code 임시 문서로 대체했다.

## 초기 작업 검증 결과

- Flutter 3.41.7 / Dart 3.11.5
- pub get 성공, format 검사 변경 0, analyze 문제 0
- flutter test: 11개 통과 (채널 호출 순서, 오류 후 재시도 포함)
- Windows Release build 및 flutter run Debug build/실행 성공
- 수동 확인: 투명 배경, 한국어 네 문구, 앱 전면 전환 후 overlay 유지,
  숨김 후 재표시, 표시 상태에서 메인 앱 종료 후 창 소멸
- 미검증: 메모장 위 입력 통과(클릭/스크롤/키보드), 생성/종료 반복,
  포커스를 유지한 외부 앱 시나리오, 장시간 자원 누수
- GitHub Actions는 실행하지 않음

수동 검증 도구의 접근성 인덱스가 갱신되는 문제가 있어 버튼은 화면 좌표로 확인했다.
흰 배경에서 흰 글자가 흐리게 보이는 것을 관찰했다. 다음 검증은 어두운 일반 프로그램
위에서 가독성과 입력 통과를 함께 확인하고, 필요하면 텍스트 외곽선/알파 렌더링을 검토한다.
