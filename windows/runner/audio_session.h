#ifndef RUNNER_AUDIO_SESSION_H_
#define RUNNER_AUDIO_SESSION_H_

#include <Windows.h>
#include <unknwn.h>

#include <audioclient.h>
#include <winrt/base.h>

#include <chrono>
#include <cstdint>
#include <vector>

// Records what the default output device plays as 16 kHz mono 16-bit PCM.
// Methods throw winrt::hresult_error when a Windows API fails.
class AudioSession {
 public:
  AudioSession();
  ~AudioSession();

  AudioSession(const AudioSession&) = delete;
  AudioSession& operator=(const AudioSession&) = delete;

  // Returns the audio recorded since the previous call without waiting.
  std::vector<std::uint8_t> Read();

 private:
  winrt::com_ptr<IAudioClient> client_;
  winrt::com_ptr<IAudioCaptureClient> capture_;
  std::chrono::steady_clock::time_point last_read_;
};

#endif  // RUNNER_AUDIO_SESSION_H_
