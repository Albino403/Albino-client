# 화면 번역

## 서버 연동 (TRN-02, ERR-02~04)

`POST /api/v1/screen-translations`로 이미지 한 장을 보내 문자 인식과 번역 결과를 함께 받는다. 계약의 기준은 Albino-server의 `docs/openapi.json`이다.

- 서버 주소는 `--dart-define=API_BASE_URL=...`로 전달한다. 기본 주소는 정하지 않았다.
- 통합 API를 사용한다. 분리 API(`/ocr` → `/translations`)는 요청이 두 번이라 네트워크 시간이 늘어난다. 실제 환경에서 지연을 잰 뒤 다시 정한다.
- 같은 `sessionId`를 보내면 서버가 같은 화면의 문자 인식을 건너뛴다. 번역을 끝내면 `DELETE /sessions/{sessionId}`로 지운다.
- `bbox`는 보낸 이미지 기준 픽셀이다. 영역만 잘라 보냈다면 영역의 원점을 더해야 프레임 좌표가 된다.
- 이미지, 원문, 번역문은 로그와 오류 메시지에 남기지 않는다.

### 오류

`ApiException.code`는 서버 오류 코드이거나 아래 클라이언트 코드다.

| 코드 | 의미 | 다시 시도 |
| --- | --- | --- |
| `network_error` | 서버에 연결할 수 없음 | 가능 |
| `network_timeout` | 12초 안에 응답이 없음 | 가능 |
| `invalid_api_response` | 응답 형식이 계약과 다름 | 불가 |
| 서버 코드 (429, 500, 502, 503, 504) | 요청 제한 또는 일시적인 서버 오류 | 가능 |
| 서버 코드 (그 밖의 4xx) | 잘못된 요청 | 불가 |

## HTTP 클라이언트 선정

`dart:io`의 `HttpClient`를 사용한다.

| 항목 | `HttpClient` | Dio |
| --- | --- | --- |
| 의존성 | 없음 | 패키지 추가 |
| 시간 제한·취소 | `connectionTimeout`, `timeout`, `abort`로 처리 | 내장 |
| multipart | 직접 작성 (필드 4개와 파일 1개) | 내장 |
| 인터셉터 | 없음 | 내장 |

현재 호출은 두 종류이고 인증이나 토큰 갱신이 없어 Dio가 줄여 주는 코드가 적다. 인증이 생기거나 엔드포인트가 늘면 다시 비교한다.
