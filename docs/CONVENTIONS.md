# Albino 개발 규약

## 코드와 폴더

- 클래스와 enum은 `PascalCase`, 변수와 함수는 `camelCase`를 사용한다.
- Dart 파일과 폴더는 `snake_case`를 사용한다.
- 비동기 함수는 `Future<T>` 또는 `Stream<T>` 반환 타입을 명시한다.
- 가능한 값은 `const` 또는 `final`로 선언하고 `dynamic`은 외부 경계에서도 즉시 안전한 타입으로 변환한다.
- import는 Dart SDK, 외부 package, 프로젝트 package 순으로 나누고 각 그룹 안에서 정렬한다.
- 주석은 코드 번역이 아니라 선택 이유, 제약, 수명주기 같은 구현 의도를 설명한다.
- 린트 무시는 사유와 최소 범위가 명확한 경우에만 허용한다.

Feature 코드는 `lib/features/<feature>/` 안에 둔다. 실제 필요가 생겼을 때만 다음 하위 폴더를 추가한다.

```text
feature/
├── data/          # 외부 데이터 변환 및 데이터 소스
├── domain/        # 기능 모델과 규칙
└── presentation/  # 화면, 위젯, 상태
```

Repository, UseCase, DTO, 추상 인터페이스는 교체 가능한 구현이나 실제 도메인 규칙이 생기기 전에 만들지 않는다.

## 상태 관리

현재는 공유 비즈니스 상태가 없어 Riverpod을 설치하지 않는다. 단일 위젯의 일시적 UI 상태는 Flutter 기본 상태로 관리한다.

두 화면 이상에서 공유되거나 비동기 생명주기·의존성 주입이 필요한 첫 기능에서 `flutter_riverpod` 도입을 별도 PR로 검토한다. 도입 시 규칙은 다음과 같다.

- Provider는 해당 기능의 `presentation/` 또는 기능 공통 진입 파일에 둔다.
- 로딩, 데이터, 실패 상태를 구분하고 예외를 UI에 직접 노출하지 않는다.
- 상태 로직에서 `BuildContext`를 보관하거나 내비게이션을 직접 수행하지 않는다.
- 전역 Provider는 앱 전체에서 실제로 공유되는 의존성에만 사용한다.

## 네트워크와 환경 설정

화면 번역 API는 `dart:io`의 `HttpClient`로 호출한다. 선정 이유는 `docs/TRANSLATION.md`에 기록한다. `AppConfig`가 `APP_ENV`와 선택적 `API_BASE_URL`을 관리한다.

- 환경은 `development`와 `production`만 허용한다.
- Base URL은 절대 HTTP/HTTPS URL만 허용하며 운영 주소를 임의로 정하지 않는다.
- 비밀 키, 토큰, 개인정보는 Dart define, 소스, 로그 또는 Git에 저장하지 않는다.
- 연결·응답 타임아웃과 취소를 처리하고 실패는 `ApiException`으로 변환한다.
- Dio는 인증이나 여러 엔드포인트처럼 직접 구현이 부담되는 요구가 생기면 다시 검토한다.
- 인증·토큰 갱신은 실제 서버 계약이 정해진 이후에만 추가한다.

## 테마와 라우팅

- `core/theme/` 값은 피그마 승인 전까지 임시 토큰이다.
- 확정되지 않은 색상, 글꼴, 간격을 제품 디자인으로 간주하지 않는다.
- 공통 위젯은 두 곳 이상에서 동일한 행위와 표현이 반복될 때만 `shared/widgets/`로 이동한다.
- 현재 화면이 하나이므로 go_router를 설치하지 않는다. 두 번째 경로, 딥링크 또는 중첩 내비게이션 요구가 생기면 별도 PR에서 도입한다.

## 오류와 로그

- 앱 경계 오류는 안정적인 `code`, 사용자에게 직접 노출하지 않는 `message`, 선택적 `details`를 제공한다.
- Dart 네이티브 오류는 `NativePlatformException`으로 변환한다.
- C++는 예외가 Flutter 엔진 경계를 넘어가지 않게 하고 MethodChannel 오류로 반환한다.
- `print`와 `std::cout`를 임시 디버깅 목적으로 커밋하지 않는다.
- 로그에 토큰, 요청 본문, 사용자 입력, 화면 캡처 데이터를 기록하지 않는다.

## Dart와 C++ 책임

- Dart 기능 코드는 `NativeChannel`을 통해서만 Windows 네이티브 기능을 호출한다.
- 채널 이름은 `albino/native`, 메서드 이름은 `<feature>.<action>` 형식을 사용한다.
- `native_channel.cpp`는 라우팅과 공통 예외 변환만 담당한다.
- Windows API와 자원 수명주기는 기능별 `*_handler.cpp`가 담당한다.
- 네이티브 자원은 종료, 취소, 대상 소멸 경로에서 모두 해제한다.

## 브랜치와 커밋

- `main`: 안정 브랜치. 직접 개발하지 않는다.
- `develop`: 개발 통합 브랜치.
- `feat/<issue-number>-<description>`: 기능 개발.
- `fix/<issue-number>-<description>`: 버그 수정.
- `chore/<issue-number>-<description>`: 설정과 환경.
- `refactor/<issue-number>-<description>`: 동작을 바꾸지 않는 구조 개선.

커밋은 Gitmoji와 Conventional Commit을 함께 사용한다.

```text
✨ feat: add capture target model
🐛 fix: release native frame resources
♻️ refactor: separate native channel routing
📝 docs: document local setup
✅ test: cover invalid app configuration
🔧 chore: pin Flutter SDK version
👷 ci: add Windows validation workflow
🎨 style: apply Dart formatting
```

한 커밋에는 한 가지 목적만 포함한다. 공용 파일(`pubspec.yaml`, `lib/main.dart`, CMake, 테마, 라우터)은 작업 전에 담당자와 변경 범위를 공유한다.

## PR과 테스트

- PR은 관련 Issue, 작업 목적, 주요 변경, 검증 결과와 리뷰 지점을 작성한다.
- UI 변경이 있으면 스크린샷을 첨부한다.
- `develop`에는 CI 성공 후 병합한다. 리뷰는 선택이다. `main`에는 승인 1명과 CI 성공이 필요하다.
- 테스트 파일은 대상 경로를 반영하여 `test/`에 두고 `_test.dart`로 끝낸다.
- 동작, 오류 경계 또는 회귀 가능성을 검증하지 않는 의미 없는 테스트는 추가하지 않는다.
