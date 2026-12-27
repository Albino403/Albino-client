# 번역문 음성 읽기 (TTS)

번역문을 자연스러운 AI 음성(Supertonic 3의 M3)으로 읽는다. 모델이 없거나 동작하지 않으면 Windows에
설치된 한국어 음성(SAPI)으로 읽는다. 둘 다 PC 안에서 동작하며 서버와 Dart 패키지를 쓰지 않는다.
번역문은 메모리에만 있으며 로그에 남기지 않는다. macOS의 차이는 `docs/MACOS.md`의 소리를 따른다.

## AI 음성 모델

모델은 저장소와 앱에 들어 있지 않다. 내려받기 기능이 생기기 전까지는 폴더를 직접 지정한다. 지정하지
않으면 Windows 음성으로 읽는다.

1. [supertone-oss-archive/supertonic-3](https://huggingface.co/supertone-oss-archive/supertonic-3)의
   `onnx`, `voice_styles` 폴더(약 400MB)를 Git이 무시하는 `work/supertonic-3`에 받는다.
2. 폴더의 전체 경로를 넘겨 실행한다.

```powershell
flutter run -d windows --dart-define=SPEECH_MODEL_DIR=C:/path/to/Albino-client/work/supertonic-3
```

- 음성 읽기를 켜거나 미리 듣기를 하는 동안만 모델을 메모리(약 470MB)에 올린다.
- 8단계, CPU 스레드 2개로 만든다. 문장마다 소리가 나기까지 0.6~1.0초(Core Ultra 7 255H)가 걸리며
  CPU가 바쁘면 더 걸린다.
- 읽는 동안 다음 문장을 미리 만들어 문장 사이의 기다림을 줄인다.
- 120자가 넘는 글은 문장 단위로 나눠 먼저 만들어진 부분부터 읽는다.
- 만들거나 재생하지 못하면 읽지 못한 부분부터 Windows 음성으로 읽는다.

### 선정 이유와 대안

- Windows 음성은 기계처럼 들리며, 한국어는 구형 음성(Heami)뿐이다.
- 모델 실행에는 ONNX Runtime(MIT)이 필요하다. `windows/onnxruntime.cmake`가 버전과 해시를 고정해 받는다.
- 클라우드 음성은 서버 API, 네트워크 지연과 요금이 필요해 쓰지 않는다.
- Windows 내레이터의 자연스러운 음성은 다른 앱에 공개되지 않아 쓰지 않는다.
- Supertonic은 2026년 9월에 개발과 지원이 끝나 수정이 더 나오지 않는다.
- 모델은 OpenRAIL 라이선스다. 앱과 함께 배포하기 전에 사용 제한 조건 전달과 기계 생성 표시 의무를
  검토한다. 코드의 라이선스는 `windows/onnxruntime/NOTICE.txt`에 있다.

## 번역 결과 연결

번역 결과가 바뀔 때마다 화면에 있는 번역문 전체를 순서대로 넘긴다. 번역을 일시정지하거나 끝내면
`clear`로 읽던 소리와 남은 문장을 지운다. 개인 번역에서는 `LiveTranslation`이 이 일을 한다.

```dart
SpeechReader.shared.showSentences([
  for (final item in result.items) item.translatedText,
]);
```

- 켜고 끄는 일은 개인 번역 화면의 '번역문 음성으로 듣기'와 작은 제어 창의 '음성으로 듣기'가 한다.
  꺼져 있을 때 넘겨도 소리를 내지 않는다.
- 음성 설정의 미리 듣기는 꺼져 있어도 예시 문장을 읽고, 켜고 끈 상태를 바꾸지 않는다.
- 새로 나온 문장만 한 번에 하나씩 읽는다. 차례가 오기 전에 화면에서 사라진 문장은 읽지 않는다.
- 문자 인식이 문장을 잠깐 놓칠 수 있어, 세 번 연속 없어야 사라진 것으로 본다. 그 뒤 다시 나오면 다시 읽는다.
- 끄면 읽던 소리를 바로 멈춘다. 다시 켜면 지금 화면의 문장부터 읽는다.

## 네이티브 메서드

| 메서드 | 내용 |
| --- | --- |
| `speech.load` | `modelFolder`의 AI 음성 모델을 메모리에 올리기 시작하고 바로 돌아온다 |
| `speech.release` | AI 음성을 멈추고 모델을 메모리에서 내린다 |
| `speech.speak` | `text`(1,000자 이하)를 `rate`(-10~10) 속도로 읽기 시작하고 바로 돌아온다. 읽던 문장은 멈춘다 |
| `speech.prepare` | 다음에 읽을 `text`의 소리를 `rate` 속도로 미리 만든다. 모델이 없으면 아무 일도 하지 않는다 |
| `speech.isSpeaking` | 소리를 만들거나 읽는 중이면 `true`. 재생 중 생긴 오류도 여기서 알린다 |
| `speech.stop` | 소리를 바로 멈춘다 |

| 오류 | 의미 |
| --- | --- |
| `speech_voice_missing` | AI 음성을 쓸 수 없고 Windows에 한국어 음성도 없음 |
| `speech_failed` | 소리 출력 장치가 없거나 재생하지 못함 |
| `invalid_speech_text` | 빈 문자열이거나 너무 김 |
| `invalid_speech_rate` | 속도가 없거나 범위를 벗어남 |
| `invalid_speech_model` | 모델 폴더가 없음 |

## 제한

- 시스템 소리를 듣는 음성 자막과 함께 켜면 읽어주는 소리도 자막으로 인식될 수 있다.
- 목소리는 고를 수 없다. 속도와 켠 상태는 앱을 닫으면 저장되지 않는다.
- 속도를 바꾸면 다음 문장부터 적용된다.
