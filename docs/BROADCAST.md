# 방송 송출

앱이 직접 창이나 모니터를 캡처해 유튜브·치지직으로 송출한다. 사용자가 붙여 넣은 송출 주소와
스트림 키만 쓰며 플랫폼 로그인이나 API 연동은 없다.

아래 구성은 Windows 기준이다. 메서드와 오류 코드는 같고, macOS의 차이는 `docs/MACOS.md`의 방송을 따른다.

## FFmpeg 선정 이유

Flutter/Dart SDK와 Windows 기본 API에는 RTMP(FLV) 송출이 없다.

| 대안 | 판단 |
| --- | --- |
| FFmpeg(libav) | 그래픽 카드 인코더, AAC, FLV, RTMP(S)를 한 번에 제공해 선택했다 |
| Media Foundation + 직접 RTMP 구현 | DLL은 없지만 RTMP·TLS·재연결을 직접 만들고 유지해야 한다 |
| OBS 연동(obs-websocket) | 사용자가 OBS를 따로 설치하고 설정해야 해 앱만으로 방송할 수 없다 |

- LGPL 공유 라이브러리만 쓴다. x264 등 GPL 구성 요소는 들어 있지 않다.
- 저장소에 바이너리를 넣지 않는다. `windows/ffmpeg.cmake`가 첫 빌드 때 약 82MB를 받아 SHA-256을
  확인하고 빌드 폴더에 둔다. 해시가 다르면 빌드가 실패한다. 첫 빌드에는 인터넷이 필요하다.
- 빌드 결과 폴더에 DLL 5개(약 137MB)와 `licenses/ffmpeg`의 라이선스 고지를 복사한다.
- DLL은 방송 기능을 처음 부를 때 읽는다. DLL이 없어도 앱의 다른 기능은 동작한다.
- 버전을 바꿀 때는 `windows/ffmpeg.cmake`의 태그·이름·해시, `windows/ffmpeg/NOTICE.txt`, DLL 이름의
  숫자를 함께 바꾼다. 매일 나오는 배포본은 곧 지워지므로 월말 배포본을 쓴다.

## 구성

| 파일 | 책임 |
| --- | --- |
| `stream_handler.cpp` | `stream.*` 메서드, 인자 검사, 세션 소유 |
| `stream_session.cpp` | 방송 하나의 전체 흐름. 정해진 fps로 화면과 소리를 인코더에 넘김 |
| `stream_compositor.cpp` | GPU에서 송출 해상도로 맞추고 자막을 그림 |
| `stream_audio.cpp` | PC 소리(loopback)와 마이크를 48kHz 스테레오로 녹음 |
| `stream_encoder.cpp` | H.264와 AAC 인코딩 |
| `stream_output.cpp` | RTMP(S) 연결, 재연결, 송출 통계 |

- 번역용 `CaptureSession`과 별도의 세션으로 캡처한다. 번역과 방송을 동시에 할 수 있고
  `capture.readFrame`의 동작은 같다.
- 화면이 바뀌지 않으면 마지막 화면을 다시 보낸다. 비율이 다르면 남는 곳을 검게 채운다.
- 창은 마우스 포인터를 포함한 클라이언트 영역만 보낸다. 모니터를 방송할 때는 알비노 창을 뺀다.
- 인코더는 NVENC → QSV → AMF → Media Foundation(하드웨어) 순으로 열리는 것을 쓴다. CPU 인코딩은 하지 않는다.
- GPU에서 화면을 다 받지 못했으면 기다리지 않고 직전 화면을 다시 보낸다. 방송하는 동안 앱의 CPU
  우선순위를 한 단계 올리고 끝나면 되돌린다.
- 키 프레임은 2초마다 보낸다. 소리는 AAC 160kbps다.
- 전송이 밀리면 오래된 화면을 버리고 새 키 프레임부터 보낸다.
- 화면, 소리, 스트림 키는 파일이나 로그로 남기지 않는다. 주소가 찍힐 수 있는 FFmpeg 로그는 끈다.

## 메서드

| 메서드 | 내용 |
| --- | --- |
| `stream.info` | FFmpeg 버전과 라이선스 |
| `stream.start` | `kind`, `handle`, `width`, `height`, `fps`, `bitrateKbps`, `microphone`, `address`, `key`로 시작 |
| `stream.status` | `state`(`connecting`, `live`, `reconnecting`, `failed`), `error`, `fps`, `bitrateKbps`, `droppedFrames`, `reconnects`, `sound`, `microphone`, `minimized` |
| `stream.setCaptions` | `frameWidth`, `frameHeight`와 `items`(`text`, `x`, `y`, `width`, `height`). 빈 목록이면 지움 |
| `stream.readPreview` | 시청자에게 보내는 화면의 작은 JPEG. 새 화면이 없으면 null |
| `stream.stop` | 방송을 끝냄 |

`stream.start`는 연결을 기다리지 않는다. 연결 결과와 이후 오류는 `stream.status`로 확인한다.

| 오류 | 의미 |
| --- | --- |
| `stream_unavailable` | FFmpeg DLL이 없음 |
| `invalid_stream_arguments`, `invalid_stream_captions` | 인자가 잘못됨. 메시지에 값을 넣지 않는다 |
| `stream_not_started` | 시작한 방송이 없음 |
| `stream_connect_failed` | 서버에 닿지 못함 |
| `stream_rejected` | 서버가 연결을 받지 않거나 바로 끊음. 대부분 잘못된 키 |
| `stream_network_lost` | 방송 중 끊긴 뒤 3초 간격으로 다시 연결했지만 계속 실패함 |
| `stream_no_encoder`, `stream_encoder_failed` | 쓸 수 있는 인코더가 없거나 인코딩 중 실패함 |
| `stream_capture_failed`, `stream_failed` | 화면 캡처나 그 밖의 처리가 실패함 |
| `capture_target_closed`, `capture_target_protected` | 대상이 닫혔거나 캡처를 막음 |

소리 장치가 바뀌거나 사라지면 방송은 유지하고 새 기본 장치를 1초마다 찾는다. 그동안은 무음이며
`sound`, `microphone`이 `false`다.

## 번역 자막

개인 번역 모드에서 번역하는 동안 `BroadcastController.showTranslation`이 결과를 넘긴다. 번역하는 창과
방송하는 창이 같거나, 방송하는 모니터 안에 번역하는 창이 있을 때만 넣는다. 글자는 원래 위치를
덮고 상자에 맞게 크기를 줄인다. 색과 모양은 디자인 확정 전 임시 스타일이다.

## 제한

- 화면은 번역 결과보다 먼저 송출된다. 자막은 번역이 끝난 뒤 바뀐다.
- 화면을 스크롤하면 오버레이 번역은 글자를 따라가지만 방송 자막은 다음 번역까지 제자리에 있다.
- PC에서 나는 모든 소리가 방송된다. 특정 프로그램 소리만 고르거나 음량을 조절할 수 없다.
- 방송 화면을 벗어나면 스트림 키 입력이 지워진다. 진행 중인 방송은 계속된다.
- 다른 프로그램이 CPU를 모두 쓰면 1080p60은 화면을 놓칠 수 있다. 그래서 기본값은 1080p30이다.

## 측정

Intel Core Ultra 7 255H, Arc 140T, Windows 11에서 로컬 RTMP 서버로 송출했다. CPU 1코어를 1.0으로 적는다.

| 조건 | fps | 비트레이트 | CPU |
| --- | --- | --- | --- |
| 1080p30 창 + 마이크, 5분 연속 | 30.0 (놓친 화면 0, 끊김 0) | 약 6Mbps | 0.34 |
| 1080p60 창, 10초 | 60.0 (놓친 화면 0) | 약 8Mbps | 0.58 |
| 720p60 창, 10초 | 약 60 | 설정값 근처 | 0.32 |

유튜브·치지직 실제 송출, RTMPS, NVIDIA·AMD 그래픽 카드는 아직 확인하지 않았다.
