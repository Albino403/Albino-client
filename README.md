# Albino Client

Albino는 게임 및 영상 화면의 외국어를 번역해 원본 위치에 표시하기 위한 Flutter Windows 데스크톱 클라이언트입니다. 공통 기반과 파트 B 투명 오버레이 PoC를 포함합니다. 실행 화면은 기능 검증용 임시 UI입니다. 상세 구현과 제약은 `docs/OVERLAY_POC.md`를 확인합니다.

현재 작은 번역 제어 창은 디자인 교체 전 기능 검증용입니다. 최종 디자인은 보류 중이며, Mock 동작과 파트 A 연동 경계는 `docs/TEMPORARY_UI.md`를 확인합니다.

## 기술 스택

- Flutter `3.41.7` stable
- Dart `3.11.5`
- Windows Desktop / C++17
- Flutter MethodChannel + Windows C++ runner
- `flutter_lints`
- GitHub Actions Windows CI

Riverpod, Dio, go_router는 현재 실제 사용 사례가 없어 설치하지 않았습니다. 도입 기준은 `docs/CONVENTIONS.md`에 기록되어 있습니다.

## 개발 환경 설치

필수 도구:

- Windows 10 또는 11
- Git
- Visual Studio 2022 이상
- Visual Studio의 **Desktop development with C++** 워크로드
- Windows 10/11 SDK와 C++ CMake tools

Flutter 버전은 `.fvmrc`로 고정합니다. 팀 개발에서는 FVM 사용을 권장합니다.

```powershell
dart pub global activate fvm
fvm install
fvm flutter doctor -v
fvm flutter pub get
```

FVM을 사용하지 않는 경우에도 Flutter `3.41.7`과 Dart `3.11.5`가 정확히 일치해야 합니다.

```powershell
flutter --version
flutter doctor -v
flutter pub get
```

`.fvm/`의 SDK와 심볼릭 링크는 로컬 파일이므로 Git에 포함하지 않습니다. `.fvmrc`, `pubspec.yaml`, CI의 Flutter 버전은 같은 PR에서 함께 변경합니다. SDK 업그레이드는 두 개발자의 합의와 전체 검증 후에만 진행합니다.

## 실행 방법

개발 환경은 기본값이므로 다음 명령으로 실행할 수 있습니다.

```powershell
fvm flutter run -d windows
```

Dart define을 명시하려면 다음 형식을 사용합니다.

```powershell
fvm flutter run -d windows `
  --dart-define=APP_ENV=development `
  --dart-define=API_BASE_URL=https://dev-api.example.test
```

- `APP_ENV`: `development` 또는 `production`, 기본값은 `development`
- `API_BASE_URL`: 선택 사항. 절대 HTTP/HTTPS URL만 허용. 같은 와이파이의 서버에 연결하는 방법은 `docs/TRANSLATION.md` 참고

실제 개발·운영 서버 주소가 확정되기 전에는 예시 주소를 제품 설정으로 사용하지 않습니다. 비밀 키와 토큰은 Dart define 또는 저장소에 넣지 않습니다.

## 검증

```powershell
fvm dart format --output=none --set-exit-if-changed .
fvm flutter analyze
fvm flutter test
fvm flutter build windows
```

FVM 없이 동일한 Flutter 버전을 사용하는 경우 `fvm` 접두사를 제외할 수 있습니다.

## 프로젝트 구조

```text
lib/
├── main.dart
├── app/
│   ├── app.dart              # 앱 루트와 전역 Material 설정
│   └── router/               # 실제 두 번째 경로가 생길 때 확장
├── core/
│   ├── config/               # Dart define 환경 설정
│   ├── constants/            # 앱 공통 상수
│   ├── errors/               # 공통 오류 계약
│   ├── network/              # API 도입 시 공통 클라이언트
│   ├── platform/             # Dart 네이티브 경계
│   ├── theme/                # 피그마 승인 전 임시 디자인 토큰
│   └── utils/                # 실제 공용 유틸리티 발생 시 사용
├── shared/
│   └── widgets/              # 반복 사용이 확인된 공통 위젯
└── features/
    ├── capture/
    ├── overlay/
    ├── translation/
    └── settings/
windows/
├── flutter/
└── runner/                   # C++ runner, 채널 router와 기능 handler
macos/
├── Runner/                   # Swift runner, 채널 router와 기능 handler
└── RunnerTests/              # Swift 단위 테스트
test/
docs/
└── CONVENTIONS.md
.github/
├── ISSUE_TEMPLATE/
├── pull_request_template.md
└── workflows/ci.yml
```

빈 디렉터리의 `.gitkeep`은 첫 실제 파일을 추가할 때 제거합니다. 기능 내부의 data/domain/presentation 구조도 실제 책임이 생길 때만 만듭니다.

## Windows 네이티브 연동

- 공통 MethodChannel: `albino/native`
- 메서드 형식: `<feature>.<action>`
- 현재 연결 검증 메서드: `platform.getInfo`
- Dart 호출 경계: `lib/core/platform/native_channel.dart`
- C++ 공통 router: `windows/runner/native_channel.cpp`
- Windows API 책임: 기능별 `*_handler.cpp`

C++ 오류는 MethodChannel 오류로 반환하고 Dart에서는 `NativePlatformException`으로 변환합니다. 오버레이 PoC는 `overlay.create/show/hide/close`를 사용합니다.

macOS는 같은 채널을 `macos/Runner`의 Swift로 구현합니다. 실행 방법과 차이는 `docs/MACOS.md`를 따릅니다.

## 협업 방식

- `main`: 안정 코드, 직접 개발 금지
- `develop`: 개발 통합
- `feat/<issue-number>-<description>`: 기능
- `fix/<issue-number>-<description>`: 버그 수정
- `chore/<issue-number>-<description>`: 환경과 설정
- `refactor/<issue-number>-<description>`: 리팩터링

작업은 Issue 생성, 담당 브랜치 작업, PR 작성, CI, 병합 순서로 진행합니다. `develop` 병합에는 리뷰가 선택이고, `main` 병합에는 승인 1명이 필요합니다. `pubspec.yaml`, `lib/main.dart`, CMake, 테마와 라우팅 파일은 충돌 가능성이 높으므로 변경 전에 담당자와 범위를 공유합니다.

커밋은 Gitmoji와 Conventional Commit을 함께 사용합니다.

```text
✨ feat: add feature
🐛 fix: resolve defect
📝 docs: update documentation
✅ test: add coverage
🔧 chore: update configuration
👷 ci: update workflow
```

상세 규약은 `docs/CONVENTIONS.md`, AI 도구 작업 규칙은 `AGENTS.md`를 확인합니다.

## CI

GitHub Actions의 `CI` workflow는 다음 이벤트에서 Windows runner로 실행됩니다.

- `main`, `develop` 대상 Pull Request
- `main`, `develop` 브랜치 push

검증 순서는 checkout, Flutter `3.41.7` 설치, 버전 출력, `pub get`, format 검사, analyze, test, Windows build입니다. workflow는 `contents: read` 권한만 사용하고 중복 실행을 취소합니다. 실제 GitHub Actions 실행 전에는 CI 성공으로 간주하지 않습니다.
