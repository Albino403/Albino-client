#ifndef RUNNER_STREAM_AUDIO_H_
#define RUNNER_STREAM_AUDIO_H_

#include <Windows.h>
#include <unknwn.h>

#include <audioclient.h>
#include <mmdeviceapi.h>
#include <winrt/base.h>

#include <chrono>
#include <cstdint>
#include <string>
#include <vector>

constexpr int kStreamSampleRate = 48000;
constexpr int kStreamChannels = 2;

// One recorded device on a shared timeline of samples. Follows the default
// device: when it is lost or replaced, the timeline continues with silence
// until the new one is open.
class StreamAudioTrack {
 public:
  // |flow| is eRender for the sound of the PC and eCapture for the microphone.
  // |origin| is the QueryPerformanceCounter time of sample 0 in 100 ns.
  StreamAudioTrack(EDataFlow flow, std::int64_t origin);
  ~StreamAudioTrack();

  StreamAudioTrack(const StreamAudioTrack&) = delete;
  StreamAudioTrack& operator=(const StreamAudioTrack&) = delete;

  // Whether a device is being recorded now.
  bool available() const { return capture_ != nullptr; }

  // Moves everything recorded so far onto the timeline. Never throws.
  void Poll();

  // Adds samples [position, position + frames) to interleaved stereo |mix| and
  // forgets everything before their end.
  void MixInto(std::int64_t position, int frames, float* mix);

 private:
  void Open();
  void Close();
  void Append(const float* data, UINT32 frames, std::int64_t position);
  std::wstring DefaultDeviceId() const;

  const EDataFlow flow_;
  const std::int64_t origin_;
  winrt::com_ptr<IMMDeviceEnumerator> enumerator_;
  winrt::com_ptr<IAudioClient> client_;
  winrt::com_ptr<IAudioCaptureClient> capture_;
  std::wstring device_id_;
  std::chrono::steady_clock::time_point next_check_{};
  // Position of the first sample in |samples_|.
  std::int64_t start_ = 0;
  std::vector<float> samples_;
};

#endif  // RUNNER_STREAM_AUDIO_H_
