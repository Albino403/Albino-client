#include "audio_session.h"

#include <mmdeviceapi.h>

#include <algorithm>
#include <cstddef>

namespace {

constexpr DWORD kSampleRate = 16000;
constexpr WORD kBytesPerFrame = 2;

// Long enough to survive a slow UI frame between two reads. It also keeps one
// read below the server's limit of 64000 bytes.
constexpr REFERENCE_TIME kBufferDuration = 10'000'000;  // 1 second.
constexpr std::chrono::milliseconds kMaxSilence{1000};

}  // namespace

AudioSession::AudioSession() {
  const auto enumerator = winrt::create_instance<IMMDeviceEnumerator>(
      __uuidof(MMDeviceEnumerator));
  winrt::com_ptr<IMMDevice> device;
  winrt::check_hresult(enumerator->GetDefaultAudioEndpoint(eRender, eConsole,
                                                           device.put()));
  winrt::check_hresult(device->Activate(__uuidof(IAudioClient), CLSCTX_ALL,
                                        nullptr, client_.put_void()));

  WAVEFORMATEX format{};
  format.wFormatTag = WAVE_FORMAT_PCM;
  format.nChannels = 1;
  format.nSamplesPerSec = kSampleRate;
  format.wBitsPerSample = 16;
  format.nBlockAlign = kBytesPerFrame;
  format.nAvgBytesPerSec = kSampleRate * kBytesPerFrame;

  // AUTOCONVERTPCM lets Windows convert the device's own format.
  winrt::check_hresult(client_->Initialize(
      AUDCLNT_SHAREMODE_SHARED,
      AUDCLNT_STREAMFLAGS_LOOPBACK | AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM |
          AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY,
      kBufferDuration, 0, &format, nullptr));
  winrt::check_hresult(client_->GetService(__uuidof(IAudioCaptureClient),
                                           capture_.put_void()));
  winrt::check_hresult(client_->Start());
  last_read_ = std::chrono::steady_clock::now();
}

AudioSession::~AudioSession() {
  if (client_) {
    client_->Stop();
  }
}

std::vector<std::uint8_t> AudioSession::Read() {
  std::vector<std::uint8_t> pcm;
  UINT32 packet_frames = 0;
  winrt::check_hresult(capture_->GetNextPacketSize(&packet_frames));
  while (packet_frames > 0) {
    BYTE* data = nullptr;
    UINT32 frames = 0;
    DWORD flags = 0;
    winrt::check_hresult(
        capture_->GetBuffer(&data, &frames, &flags, nullptr, nullptr));
    const std::size_t size = static_cast<std::size_t>(frames) * kBytesPerFrame;
    if ((flags & AUDCLNT_BUFFERFLAGS_SILENT) != 0) {
      pcm.resize(pcm.size() + size, 0);
    } else {
      pcm.insert(pcm.end(), data, data + size);
    }
    winrt::check_hresult(capture_->ReleaseBuffer(frames));
    winrt::check_hresult(capture_->GetNextPacketSize(&packet_frames));
  }

  const auto now = std::chrono::steady_clock::now();
  if (pcm.empty()) {
    // Loopback delivers nothing while no program plays sound. The server needs
    // that silence to know that a sentence has ended.
    const auto silence = std::min(
        std::chrono::duration_cast<std::chrono::milliseconds>(now - last_read_),
        kMaxSilence);
    pcm.resize(static_cast<std::size_t>(silence.count()) * kSampleRate / 1000 *
                   kBytesPerFrame,
               0);
  }
  last_read_ = now;
  return pcm;
}
