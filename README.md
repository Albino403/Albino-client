# Albino Client

Albino는 게임 및 영상 화면의 영어 문자를 한국어로 번역해 표시하는 Windows 데스크톱 클라이언트입니다. 현재 저장소에는 서비스 기능 없이 Flutter Windows 프로젝트의 초기 개발 환경만 구성되어 있습니다.

## 개발 환경

- Flutter `3.41.7` (stable, revision `cc0734ac71`)
- Dart `3.11.5`
- Windows 10/11
- Visual Studio 2022의 **Desktop development with C++** 워크로드

팀원은 기능 개발을 시작하기 전에 `flutter --version` 결과가 위 버전과 같은지 확인합니다. 버전이 다르면 FVM 같은 Flutter 버전 관리 도구로 `3.41.7`을 선택하거나, 공식 SDK의 동일 버전을 설치합니다. Flutter 업그레이드는 두 개발자가 합의한 별도 PR에서만 진행합니다.

## 시작하기

```powershell
flutter doctor -v
flutter pub get
flutter run -d windows
```

품질 검증 명령은 다음과 같습니다.

```powershell
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build windows
```

## 프로젝트 구조

```text
lib/
├── main.dart
├── app/                 # 앱 진입 구성과 전역 UI 설정
├── core/
│   ├── constants/       # 공통 상수
│   ├── network/         # 추후 네트워크 공통 코드
│   └── platform/        # Windows 네이티브 연동 경계
└── features/
    ├── capture/         # 화면 입력 기능
    ├── overlay/         # 번역 결과 표시 기능
    ├── translation/     # 번역 흐름
    └── settings/        # 사용자 설정
windows/                 # Flutter Windows runner 및 C++ 코드
test/                    # 테스트
```

빈 디렉터리의 `.gitkeep`은 첫 구현 파일을 추가할 때 함께 제거합니다.

## Windows 네이티브 연동

- 공통 MethodChannel 이름은 `albino/native`입니다.
- 메서드 이름은 `<feature>.<action>` 형식을 사용합니다. 현재 연결 검증용 `platform.getInfo`를 제공합니다.
- Dart에서는 `lib/core/platform/native_channel.dart`를 통해서만 호출합니다.
- C++의 `native_channel.cpp`는 기능 접두사를 라우팅하고, 기능별 `*_handler.cpp`가 Windows API 호출을 담당합니다.
- C++ 오류는 MethodChannel 오류 코드로 반환되며 Dart에서 `NativePlatformException`으로 변환됩니다.

캡처와 오버레이 handler는 해당 기술 검증 단계에서 별도 파일로 추가합니다. 현재 채널에는 화면 캡처, 창 제어 또는 오버레이 기능이 포함되어 있지 않습니다.

## 브랜치와 협업

- `main`: 배포 가능한 안정 코드
- `develop`: 기능 통합 및 검증
- `feat/<topic>`: 기능 개발 (`develop`에서 분기)
- `fix/<topic>`: 버그 수정 (`develop`에서 분기, 긴급 수정은 팀 합의)

두 개발자는 같은 파일을 동시에 수정하지 않도록 작업 시작 전에 담당 폴더를 정합니다. 예를 들어 개발자 A는 `features/capture`, `features/overlay`, `core/platform`, `windows`를 맡고, 개발자 B는 `features/translation`, `features/settings`, `core/network`, `app`을 맡습니다. 공용 파일(`pubspec.yaml`, `main.dart`, CMake 파일)은 이슈나 PR에서 변경 목적을 먼저 공유합니다.

브랜치 생성과 원격 반영은 초기 설정 커밋을 검토한 뒤 수행합니다. 권장 순서는 첫 커밋을 `main`에 반영한 후 `develop`을 만들고, 각 작업은 `develop` 기반의 짧은 기능 브랜치에서 진행하는 것입니다.

## 커밋과 PR 규칙

- 커밋은 한 가지 목적만 담고 `type: summary` 형식을 사용합니다.
- 권장 type: `feat`, `fix`, `chore`, `docs`, `test`, `refactor`.
- 예: `chore: initialize Flutter Windows project`
- PR은 `develop`을 기본 대상으로 하며 목적, 주요 변경, 검증 결과, 관련 이슈를 적습니다.
- 최소 한 명의 다른 개발자가 리뷰하고 CI 또는 로컬 검증을 통과한 뒤 병합합니다.
- 생성 파일, 빌드 산출물, 비밀값은 커밋하지 않습니다.

현재 단계에서는 캡처, OCR/STT, 번역 API, 오버레이, 인증 기능을 구현하지 않습니다.
