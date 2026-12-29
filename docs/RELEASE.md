# 설치 파일 배포

`.github/workflows/release.yml`이 Windows와 Mac 설치 파일을 만들어 GitHub Releases에 올린다.

## 실행

1. GitHub의 **Actions → Release → Run workflow**를 누른다.
2. 버전(예: `0.1.0`)과 번역 서버 주소를 입력한다. `/api/v1`은 붙이지 않는다.
3. 끝나면 `v<버전>` Release에 `ALBINO-windows.zip`과 `ALBINO-mac.zip`이 올라간다. 바로 공개된다.

같은 버전의 Release가 이미 있으면 실패한다. 버전을 올려 다시 실행한다.

## Windows 설치 파일

`.github/workflows/installer.yml`이 Release의 `ALBINO-windows.zip`을 `ALBINO-setup.exe` 하나로 묶어 같은 Release에 올린다.
실행하면 관리자 권한 없이 설치되고 앱이 바로 열린다. 다시 설치해도 앱 옆의 `server.txt`는 유지된다.

- GitHub에서 Release를 직접 만들면 자동으로 실행된다. 올라오기까지 몇 분 걸린다.
- `release.yml`로 만든 Release는 자동으로 이어지지 않는다. **Actions → Installer → Run workflow**에 태그(예: `v0.1.0`)를 넣어 실행한다.
- 다운로드 사이트의 Windows 버튼이 이 파일을 가리키므로 Release마다 있어야 한다.

## 주의

- 서버 주소는 앱에 들어가므로 받은 사람이 알 수 있다. 저장소에는 적지 않지만 Actions 기록에는 남는다.
- 접속 토큰(`APP_TOKEN`)은 입력하지 않는다. 앱에 넣으면 누구나 꺼내 볼 수 있다. 토큰을 켠 서버를 쓰면
  사용자가 앱의 설정에서 직접 저장해야 한다.
- 서명하지 않은 앱이라 처음 열 때 Windows SmartScreen과 macOS의 경고가 나온다.
- AI 음성 모델은 들어 있지 않다. 운영체제의 한국어 음성으로 읽는다. (`docs/SPEECH.md`)

## 다운로드 주소

가장 최근 Release를 가리키는 고정 주소다.

- `https://github.com/Albino403/Albino-client/releases/latest/download/ALBINO-setup.exe`
- `https://github.com/Albino403/Albino-client/releases/latest/download/ALBINO-windows.zip`
- `https://github.com/Albino403/Albino-client/releases/latest/download/ALBINO-mac.zip`
