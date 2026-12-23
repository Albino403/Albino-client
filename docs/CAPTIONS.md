# 영상 자막 번역

PC에서 재생되는 소리를 서버로 보내 자막으로 번역한다. (STT-01~03, ERR-06)

`CaptionController → SystemAudioSource(audio.*) → WASAPI`
`CaptionController → AudioStreamApi → WS /api/v1/audio-stream`

## 소리 수집

| 메서드 | 결과 |
| --- | --- |
| `audio.start` | 기본 출력 장치 녹음 시작. 이전 세션이 있으면 대신한다 |
| `audio.read` | 이전 호출 뒤로 쌓인 16kHz mono 16-bit PCM(Uint8List) |
| `audio.stop` | 녹음 종료. 세션이 없어도 성공한다 |

| 오류 코드 | 의미 |
| --- | --- |
| `audio_unsupported` | 소리 출력 장치가 없음 |
| `audio_device_lost` | 출력 장치가 바뀌거나 분리됨. 자동으로 다시 시작한다 |
| `audio_not_started` | 시작하지 않고 읽음 |
| `audio_failed` | Windows API 오류. `details`에 HRESULT가 들어 있음 |

- 0.2초마다 읽는다. 버퍼는 1초이며 그보다 늦게 읽으면 소리가 빠진다.
- 재생 중인 소리가 없으면 Windows가 데이터를 주지 않으므로 무음을 채운다. 서버는 무음으로 문장의 끝을 찾는다.
- 기본 출력 장치의 모든 소리를 가져온다. 특정 프로그램만 고르거나 마이크를 쓰지는 않는다.
- 소리는 메모리에서만 다루며 파일이나 로그로 남기지 않는다.

## 자막

- 말하는 중인 문장은 `partial`, 끝난 문장은 최근 20개까지 `finals`에 있다.
- `translatedText`가 null이면 번역하지 못한 문장이므로 원문을 보여준다.
- 서버의 음성 인식은 영어만 지원한다. 화면의 원본 언어를 자동 감지로 골라도 소리는 영어로 보낸다.
- 연결이 끊기거나 장치가 바뀌면 1초, 2초, 4초 뒤에 다시 시도하고 그래도 실패하면 `failed`가 된다.
- 화면 번역과 상태를 나누어 소리가 실패해도 화면 번역은 계속된다.
- 일시정지하면 소리 수집과 서버 연결을 모두 끝낸다.

## 파트 B 인터페이스

자막 오버레이는 `CaptionController`를 구독해 `finals.lastOrNull`과 `partial`을 그린다. 위치 정보는 없다.
