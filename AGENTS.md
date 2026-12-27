# Albino Client 작업 지침

## 우선 원칙

- 이 저장소는 Flutter 기반 Windows·macOS 데스크톱 앱이다.
- 기존 코드, 사용자 변경, 문서와 Git 이력을 임의로 삭제하거나 덮어쓰지 않는다.
- 요청 범위 밖의 기능과 리팩터링을 추가하지 않는다.
- 사용 사례가 없는 클래스, Repository, UseCase, DTO, 추상 계층을 미리 만들지 않는다.
- 새 패키지는 Flutter/Dart SDK로 해결할 수 없는 실제 요구가 생겼을 때 선정 이유와 대안을 먼저 기록한다.

## 금지 사항

명시적인 기능 요청과 검증 계획 없이 다음 작업을 수행하지 않는다.

- 화면 캡처, 오버레이, OCR/STT, 번역, 백엔드 API 연동
- 로그인, 회원가입, 토큰 갱신
- 피그마 기반 UI 퍼블리싱 또는 임의 디자인 확정
- 보호 콘텐츠나 게임 보안 우회
- 비밀 키, 토큰, 개인정보, 화면 캡처 데이터 기록
- CI 검사를 통과시키기 위한 린트·테스트 비활성화

## 환경

- Flutter `3.41.7`, Dart `3.11.5`를 사용한다.
- `.fvmrc`, `pubspec.yaml`, CI의 Flutter 버전은 항상 일치시킨다.
- Flutter SDK 변경은 별도 PR에서 전체 format, analyze, test, Windows build 결과와 함께 검토한다.
- `pubspec.lock`을 커밋하며 임의의 의존성 전체 업그레이드를 하지 않는다.

## 구조

- 앱 루트와 전역 설정은 `lib/app/`에 둔다.
- 환경, 공통 상수, 오류, 플랫폼, 테마 책임은 해당 `lib/core/` 폴더에 둔다.
- 기능 코드는 `lib/features/<feature>/`가 소유한다.
- 두 곳 이상에서 실제로 반복되는 UI만 `lib/shared/widgets/`로 이동한다.
- 기능 하위 data/domain/presentation 폴더는 실제 파일이 생길 때만 추가한다.
- 빈 폴더의 `.gitkeep`은 첫 구현 파일과 함께 제거한다.

## Dart 코드

- 클래스는 `PascalCase`, 변수와 함수는 `camelCase`, 파일과 폴더는 `snake_case`를 사용한다.
- 공개·비공개 비동기 함수의 반환 타입을 명확히 쓴다.
- 가능한 값은 `const`와 `final`로 선언한다.
- `dynamic`을 피하고 플랫폼·네트워크 응답은 경계에서 검증한다.
- import 순서와 `analysis_options.yaml` 규칙을 따른다.
- 린트 무시는 사유가 있는 최소 범위에서만 허용한다.
- UI는 상태·플랫폼·네트워크 세부 구현을 직접 소유하지 않는다.

## 상태, 네트워크와 라우팅

- 현재 Riverpod, Dio, go_router는 설치하지 않는다.
- 공유 비동기 상태, 실제 API 계약, 두 번째 경로가 생기면 각각 별도 PR에서 도입을 검토한다.
- 환경 설정은 `AppConfig`와 `--dart-define`을 사용한다.
- 운영 서버 주소를 임의로 확정하지 않는다.
- 상태 관리 로직에 `BuildContext`를 보관하지 않는다.
- 네트워크 로그에는 인증정보, 본문과 개인정보를 남기지 않는다.

## Dart와 Windows C++

- Dart 기능 코드는 `MethodChannel`을 직접 생성하지 않고 `NativeChannel`을 사용한다.
- 채널 이름은 `albino/native`, 메서드는 `<feature>.<action>` 형식을 사용한다.
- `native_channel.cpp`는 라우팅과 공통 오류 경계만 담당한다.
- 기능별 Windows API와 자원 수명주기는 `*_handler.cpp`로 분리한다.
- C++ 예외가 Flutter 엔진 경계를 넘어가지 않도록 안정적인 오류 코드로 변환한다.
- 취소, 앱 종료, 대상 소멸 시 네이티브 자원을 해제한다.
- macOS는 `macos/Runner`에서 Swift로 같은 채널, 메서드, 오류 코드를 구현한다. `NativeChannel.swift`는
  라우팅만 하고 기능은 `*Handler.swift`로 나눈다. 자세한 규칙은 `docs/MACOS.md`를 따른다.

## 테마

- `lib/core/theme/` 값은 피그마 승인 전 임시 토큰이다.
- 승인되지 않은 색상, 폰트, 간격을 최종 디자인으로 확정하지 않는다.
- 새 공통 위젯은 실제 반복 사용과 일관된 행위가 확인된 후 추가한다.

## Git과 협업

- `main`에서 직접 개발하지 않는다. 통합은 `develop`을 사용한다.
- 브랜치는 `feat/<issue>-<description>`, `fix/<issue>-<description>`, `chore/<issue>-<description>`, `refactor/<issue>-<description>` 형식을 사용한다.
- 커밋은 Gitmoji와 Conventional Commit을 함께 사용하고 한 가지 목적만 담는다.
- 공용 파일(`pubspec.yaml`, `lib/main.dart`, CMake, 테마, 라우터)은 변경 전에 담당자와 범위를 공유한다.
- PR에는 관련 Issue, 목적, 변경, 검증 결과와 리뷰 지점을 작성한다.
- `develop`에는 CI 성공 후 병합한다. 리뷰는 선택이다. `main`에는 승인 1명과 CI 성공이 필요하다.
- 사용자 승인 없이 commit, push, merge, 브랜치 생성, 원격 설정 또는 보호 규칙 변경을 수행하지 않는다.

## 완료 전 검증

Windows에서는 `./scripts/verify.ps1`로 SDK와 전체 검증을 실행한다.
실패와 미검증 항목을 구분해 보고한다. 수동 검증 및 보고 형식은
`docs/HARNESS.md`를 따른다.

```powershell
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build windows
```

- 설정 변경 시 `flutter pub get`과 관련 Unit Test를 추가로 실행한다.
- CI YAML은 문법, trigger, 권한, Action SHA를 검토한다.
- Windows 빌드를 실행할 수 없으면 성공으로 기록하지 않고 미검증 사유를 남긴다.
- 실제 GitHub Actions가 실행되지 않았다면 CI 성공으로 기록하지 않는다.

상세 코딩·상태·네트워크·브랜치 규칙은 `docs/CONVENTIONS.md`를 따른다.
