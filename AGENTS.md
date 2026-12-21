# Albino Client 작업 지침

## 범위

- 이 저장소는 Windows용 Flutter 데스크톱 앱이다.
- Dart 코드는 `lib/`, Windows C++ 연동 코드는 `windows/`에 둔다.
- Android, iOS, Web 플랫폼 파일을 추가하지 않는다.
- 기능 요청이 없는 초기 설정 작업에서는 캡처, OCR/STT, 오버레이, 백엔드 API, 인증을 구현하지 않는다.

## 코드 구성

- 앱 전역 설정은 `lib/app/`에 둔다.
- 공용 상수, 네트워크 기반 코드, 플랫폼 경계는 각각 `lib/core/constants/`, `lib/core/network/`, `lib/core/platform/`에 둔다.
- 기능 코드는 해당 `lib/features/<feature>/` 안에서 소유한다.
- Windows API 또는 MethodChannel 네이티브 구현은 `windows/`와 `lib/core/platform/`의 경계를 통해 연결한다.
- Dart 기능 코드는 `MethodChannel`을 직접 만들지 않고 `NativeChannel`을 통해 호출한다.
- MethodChannel 메서드는 `<feature>.<action>` 형식을 사용하며 C++ 기능별 handler가 처리한다.
- 네이티브 오류는 안정적인 오류 코드와 메시지로 반환하고 Dart에서는 `NativePlatformException`으로 변환한다.
- 사용 사례가 생기기 전에는 추상 클래스, 빈 인터페이스, 계층을 미리 만들지 않는다.
- 새 패키지는 표준 라이브러리나 Flutter SDK로 해결할 수 없는 경우에만 팀 합의 후 추가한다.

## 협업

- 안정 브랜치는 `main`, 통합 브랜치는 `develop`이다.
- 기능 브랜치는 `feat/<topic>`, 수정 브랜치는 `fix/<topic>` 형식을 사용한다.
- 공용 파일(`pubspec.yaml`, `lib/main.dart`, `windows/CMakeLists.txt`) 변경은 먼저 다른 개발자에게 알린다.
- 커밋 메시지는 `type: summary` 형식을 사용하고 한 커밋에는 한 가지 목적만 담는다.
- 사용자 승인 없이 commit, push, merge, 브랜치 생성 또는 원격 변경을 수행하지 않는다.

## 완료 전 검증

```powershell
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build windows
```

Windows 빌드 도구가 없거나 실행 환경이 Windows가 아니면 빌드를 성공으로 기록하지 말고 미검증 사유를 남긴다.
