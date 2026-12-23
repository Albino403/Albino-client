#include "stream_audio.h"

#include <algorithm>
#include <cstddef>

namespace {

constexpr REFERENCE_TIME kBufferDuration = 10'000'000;  // 1 second.
constexpr std::chrono::seconds kDeviceCheckInterval{1};
// Packet times jitter. Only a larger difference moves the timeline.
constexpr std::int64_t kTolerance = kStreamSampleRate / 25;  // 40 ms.
constexpr std::int64_t kMaxBuffered = kStreamSampleRate * 2;

}  // namespace

StreamAudioTrack::StreamAudioTrack(EDataFlow flow, std::int64_t origin)
    : flow_(flow),
      origin_(origin),
      enumerator_(winrt::create_instance<IMMDeviceEnumerator>(
          __uuidof(MMDeviceEnumerator))) {}

StreamAudioTrack::~StreamAudioTrack() { Close(); }

std::wstring StreamAudioTrack::DefaultDeviceId() const {
  winrt::com_ptr<IMMDevice> device;
  if (FAILED(enumerator_->GetDefaultAudioEndpoint(flow_, eConsole,
                                                  device.put()))) {
    return {};
  }
  LPWSTR id = nullptr;
  if (FAILED(device->GetId(&id))) {
    return {};
  }
  std::wstring result(id);
  CoTaskMemFree(id);
  return result;
}

void StreamAudioTrack::Open() {
  winrt::com_ptr<IMMDevice> device;
  winrt::check_hresult(
      enumerator_->GetDefaultAudioEndpoint(flow_, eConsole, device.put()));
  winrt::com_ptr<IAudioClient> client;
  winrt::check_hresult(device->Activate(__uuidof(IAudioClient), CLSCTX_ALL,
                                        nullptr, client.put_void()));

  WAVEFORMATEX format{};
  format.wFormatTag = WAVE_FORMAT_IEEE_FLOAT;
  format.nChannels = kStreamChannels;
  format.nSamplesPerSec = kStreamSampleRate;
  format.wBitsPerSample = 32;
  format.nBlockAlign = kStreamChannels * sizeof(float);
  format.nAvgBytesPerSec = kStreamSampleRate * format.nBlockAlign;

  // AUTOCONVERTPCM lets Windows convert the device's own format.
  winrt::check_hresult(client->Initialize(
      AUDCLNT_SHAREMODE_SHARED,
      (flow_ == eRender ? AUDCLNT_STREAMFLAGS_LOOPBACK : 0) |
          AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM |
          AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY,
      kBufferDuration, 0, &format, nullptr));
  winrt::com_ptr<IAudioCaptureClient> capture;
  winrt::check_hresult(
      client->GetService(__uuidof(IAudioCaptureClient), capture.put_void()));
  winrt::check_hresult(client->Start());
  client_ = client;
  capture_ = capture;
}

void StreamAudioTrack::Close() {
  if (client_) {
    client_->Stop();
  }
  capture_ = nullptr;
  client_ = nullptr;
}

void StreamAudioTrack::Poll() {
  const auto now = std::chrono::steady_clock::now();
  if (now >= next_check_) {
    next_check_ = now + kDeviceCheckInterval;
    const auto id = DefaultDeviceId();
    if (!capture_ || id != device_id_) {
      Close();
      device_id_ = id;
      try {
        if (!id.empty()) {
          Open();
        }
      } catch (const winrt::hresult_error&) {
        // The device is busy or not allowed. The next check tries again.
        Close();
      }
    }
  }
  if (!capture_) {
    return;
  }

  UINT32 packet_frames = 0;
  HRESULT hr = capture_->GetNextPacketSize(&packet_frames);
  while (SUCCEEDED(hr) && packet_frames > 0) {
    BYTE* data = nullptr;
    UINT32 frames = 0;
    DWORD flags = 0;
    UINT64 time = 0;
    hr = capture_->GetBuffer(&data, &frames, &flags, nullptr, &time);
    if (FAILED(hr)) {
      break;
    }
    const bool silent = (flags & AUDCLNT_BUFFERFLAGS_SILENT) != 0;
    const bool has_time = (flags & AUDCLNT_BUFFERFLAGS_TIMESTAMP_ERROR) == 0;
    const std::int64_t end =
        start_ + static_cast<std::int64_t>(samples_.size()) / kStreamChannels;
    const std::int64_t position =
        has_time ? (static_cast<std::int64_t>(time) - origin_) *
                       kStreamSampleRate / 10'000'000
                 : end;
    Append(silent ? nullptr : reinterpret_cast<const float*>(data), frames,
           position);
    hr = capture_->ReleaseBuffer(frames);
    if (SUCCEEDED(hr)) {
      hr = capture_->GetNextPacketSize(&packet_frames);
    }
  }
  if (FAILED(hr)) {
    Close();
  }
}

void StreamAudioTrack::Append(const float* data, UINT32 frames,
                              std::int64_t position) {
  std::int64_t end =
      start_ + static_cast<std::int64_t>(samples_.size()) / kStreamChannels;
  std::int64_t skipped = 0;
  if (position > end + kTolerance) {
    // Loopback delivers nothing while no program plays sound.
    const auto gap = std::min(position - end, kMaxBuffered);
    samples_.resize(samples_.size() +
                    static_cast<std::size_t>(gap * kStreamChannels));
  } else if (position < end - kTolerance) {
    skipped = std::min<std::int64_t>(end - position, frames);
  }
  const auto count =
      static_cast<std::size_t>((frames - skipped) * kStreamChannels);
  if (data == nullptr) {
    samples_.resize(samples_.size() + count);
  } else {
    const float* first = data + skipped * kStreamChannels;
    samples_.insert(samples_.end(), first, first + count);
  }
}

void StreamAudioTrack::MixInto(std::int64_t position, int frames, float* mix) {
  const auto buffered =
      static_cast<std::int64_t>(samples_.size()) / kStreamChannels;
  const auto first = std::max(position, start_);
  const auto last = std::min(position + frames, start_ + buffered);
  for (auto sample = first; sample < last; ++sample) {
    for (int channel = 0; channel < kStreamChannels; ++channel) {
      mix[(sample - position) * kStreamChannels + channel] +=
          samples_[static_cast<std::size_t>(
              (sample - start_) * kStreamChannels + channel)];
    }
  }
  const auto end = position + frames;
  const auto used = std::clamp<std::int64_t>(end - start_, 0, buffered);
  samples_.erase(samples_.begin(),
                 samples_.begin() +
                     static_cast<std::ptrdiff_t>(used * kStreamChannels));
  start_ = std::max(end, start_ + used);
}
