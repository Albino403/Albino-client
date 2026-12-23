#include "stream_session.h"

#include <mmsystem.h>
#include <winrt/base.h>

#include <algorithm>
#include <array>
#include <cstring>
#include <memory>
#include <utility>

#include "capture_session.h"
#include "stream_audio.h"
#include "stream_output.h"

namespace {

constexpr std::int64_t kSecond = 10'000'000;  // 100 ns units.
// Recorded sound arrives a little after it was played.
constexpr std::int64_t kSoundDelay = kSecond / 10;
constexpr int kPreviewWidth = 640;
constexpr int kPreviewHeight = 360;

std::int64_t Now() {
  LARGE_INTEGER frequency{};
  LARGE_INTEGER counter{};
  QueryPerformanceFrequency(&frequency);
  QueryPerformanceCounter(&counter);
  // Split so that a long uptime cannot overflow.
  return counter.QuadPart / frequency.QuadPart * kSecond +
         counter.QuadPart % frequency.QuadPart * kSecond / frequency.QuadPart;
}

// Sleeps with about 1 ms accuracy while it exists.
class FineTimer {
 public:
  FineTimer() { timeBeginPeriod(1); }
  ~FineTimer() { timeEndPeriod(1); }
  FineTimer(const FineTimer&) = delete;
  FineTimer& operator=(const FineTimer&) = delete;

  void SleepUntil(std::int64_t time) const {
    const auto left = time - Now();
    if (left > 0) {
      Sleep(static_cast<DWORD>((left + kSecond / 1000 - 1) /
                               (kSecond / 1000)));
    }
  }
};

// Runs the app ahead of ordinary programs while it exists. A broadcast needs
// little time but needs it for every picture, even beside a game that keeps
// all processors busy. This covers the threads of the encoder and FFmpeg too.
class BroadcastPriority {
 public:
  BroadcastPriority() : previous_(GetPriorityClass(GetCurrentProcess())) {
    SetPriorityClass(GetCurrentProcess(), ABOVE_NORMAL_PRIORITY_CLASS);
    SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_HIGHEST);
  }
  ~BroadcastPriority() {
    SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_NORMAL);
    if (previous_ != 0) {
      SetPriorityClass(GetCurrentProcess(), previous_);
    }
  }
  BroadcastPriority(const BroadcastPriority&) = delete;
  BroadcastPriority& operator=(const BroadcastPriority&) = delete;

 private:
  const DWORD previous_;
};

FfmpegPtr<AVFrame> CreateFrame(AVPixelFormat format, int width, int height) {
  FfmpegPtr<AVFrame> frame(av_frame_alloc());
  if (!frame) {
    throw StreamError{"stream_failed"};
  }
  frame->format = format;
  frame->width = width;
  frame->height = height;
  if (av_frame_get_buffer(frame.get(), 0) < 0) {
    throw StreamError{"stream_failed"};
  }
  return frame;
}

// Converts pictures between two fixed formats on a few threads.
class Converter {
 public:
  Converter(const AVFrame& from, const AVFrame& to)
      : context_(sws_alloc_context()) {
    if (!context_) {
      throw StreamError{"stream_failed"};
    }
    auto* context = context_.get();
    av_opt_set_int(context, "srcw", from.width, 0);
    av_opt_set_int(context, "srch", from.height, 0);
    av_opt_set_int(context, "src_format", from.format, 0);
    av_opt_set_int(context, "dstw", to.width, 0);
    av_opt_set_int(context, "dsth", to.height, 0);
    av_opt_set_int(context, "dst_format", to.format, 0);
    av_opt_set_int(context, "sws_flags", SWS_BILINEAR, 0);
    av_opt_set_int(context, "threads", 4, 0);
    const int* bt709 = sws_getCoefficients(SWS_CS_ITU709);
    if (sws_init_context(context, nullptr, nullptr) < 0) {
      throw StreamError{"stream_failed"};
    }
    // Full range RGB to the limited range that players expect.
    sws_setColorspaceDetails(context, bt709, 1, bt709, 0, 0, 1 << 16, 1 << 16);
  }

  void Convert(const AVFrame& from, AVFrame* to) {
    if (sws_scale_frame(context_.get(), to, &from) < 0) {
      throw StreamError{"stream_failed"};
    }
  }

 private:
  FfmpegPtr<SwsContext> context_;
};

const char* StateName(StreamOutput::State state) {
  switch (state) {
    case StreamOutput::State::kLive:
      return "live";
    case StreamOutput::State::kReconnecting:
      return "reconnecting";
    case StreamOutput::State::kFailed:
      return "failed";
    case StreamOutput::State::kConnecting:
      break;
  }
  return "connecting";
}

}  // namespace

StreamSession::StreamSession(StreamSettings settings)
    : settings_(std::move(settings)) {
  thread_ = std::thread([this] { Run(); });
}

StreamSession::~StreamSession() {
  stopping_ = true;
  thread_.join();
}

StreamStatus StreamSession::status() const {
  const std::lock_guard<std::mutex> lock(mutex_);
  return status_;
}

void StreamSession::SetCaptions(StreamCaptions captions) {
  const std::lock_guard<std::mutex> lock(mutex_);
  new_captions_ = std::move(captions);
}

std::vector<std::uint8_t> StreamSession::TakePreview() {
  preview_wanted_ = true;
  const std::lock_guard<std::mutex> lock(mutex_);
  return std::exchange(preview_, {});
}

void StreamSession::Fail(const char* code) {
  const std::lock_guard<std::mutex> lock(mutex_);
  status_.state = "failed";
  status_.error = code;
  status_.fps = 0;
  status_.bitrate_kbps = 0;
}

void StreamSession::Run() {
  // Keeps COM's worker apartment, which this thread joins, until the app ends.
  // Leaving it would unload the capture library under its own threads.
  static const HRESULT com = [] {
    CO_MTA_USAGE_COOKIE cookie{};
    return CoIncrementMTAUsage(&cookie);
  }();
  // Nothing may leave the thread: that would end the app.
  try {
    winrt::check_hresult(com);
    Broadcast();
  } catch (const StreamError& error) {
    Fail(error.code);
  } catch (const winrt::hresult_error&) {
    Fail("stream_capture_failed");
  } catch (...) {
    Fail("stream_failed");
  }
}

void StreamSession::Broadcast() {
  const auto& format = settings_.format;
  const BroadcastPriority priority;
  CaptureSession capture(settings_.window, settings_.monitor, 0, true);
  StreamCompositor compositor(capture.device(),
                              static_cast<UINT>(format.width),
                              static_cast<UINT>(format.height));
  const auto bgra =
      CreateFrame(AV_PIX_FMT_BGR0, format.width, format.height);
  const auto nv12 = CreateFrame(AV_PIX_FMT_NV12, format.width, format.height);
  const auto reduced =
      CreateFrame(AV_PIX_FMT_BGR0, kPreviewWidth, kPreviewHeight);
  Converter to_nv12(*bgra, *nv12);
  Converter to_preview(*bgra, *reduced);
  // Black until the first picture arrives.
  std::memset(bgra->data[0], 0,
              static_cast<std::size_t>(bgra->linesize[0]) * format.height);
  to_nv12.Convert(*bgra, nv12.get());

  // Destroyed in reverse: the output must go before what it was made from.
  std::unique_ptr<StreamOutput> output;
  StreamEncoder encoder(format, [&output](AVPacket* packet, bool video) {
    if (output) {
      output->Push(packet, video);
    }
  });
  const FineTimer timer;
  const std::int64_t origin = Now();
  StreamAudioTrack sound(eRender, origin);
  std::unique_ptr<StreamAudioTrack> microphone;
  if (settings_.microphone) {
    microphone = std::make_unique<StreamAudioTrack>(eCapture, origin);
  }
  // Opening the devices takes a moment. Do it before the first picture.
  sound.Poll();
  if (microphone) {
    microphone->Poll();
  }
  output = std::make_unique<StreamOutput>(
      std::move(settings_.address), std::move(settings_.key), encoder.video(),
      encoder.audio());

  const int audio_frame = encoder.audio_frame_size();
  std::vector<float> mix(
      static_cast<std::size_t>(audio_frame) * kStreamChannels);

  const std::int64_t started = Now() - origin;
  std::int64_t index = started * format.fps / kSecond;
  std::int64_t audio_position = started * kStreamSampleRate / kSecond;
  std::int64_t shown_frame = 0;
  std::int64_t late_frames = 0;
  std::int64_t report_time = origin;
  std::int64_t report_bytes = 0;
  std::int64_t report_frames = 0;
  bool redraw = true;

  while (!stopping_) {
    timer.SleepUntil(origin + index * kSecond / format.fps);
    if (capture.IsTargetClosed()) {
      throw StreamError{"capture_target_closed"};
    }
    if (capture.IsTargetProtected()) {
      throw StreamError{"capture_target_protected"};
    }

    std::optional<StreamCaptions> captions;
    {
      const std::lock_guard<std::mutex> lock(mutex_);
      captions = std::exchange(new_captions_, std::nullopt);
    }
    if (captions) {
      compositor.SetCaptions(std::move(*captions));
      redraw = true;
    }
    // Never wait for a busy GPU: until a picture is ready, the last one is
    // sent again and the broadcast keeps its pace.
    if (compositor.Read(bgra->data[0],
                        static_cast<UINT>(bgra->linesize[0]))) {
      if (av_frame_make_writable(nv12.get()) < 0) {
        throw StreamError{"stream_failed"};
      }
      to_nv12.Convert(*bgra, nv12.get());
    }
    // A still screen sends no frames; its last picture is encoded again.
    const auto newest = capture.last_frame_id();
    if (compositor.CanCompose() && (redraw || newest != shown_frame)) {
      const bool drawn = capture.UseLatestFrame(
          [&](ID3D11Texture2D* texture, const CaptureRegion& area) {
            compositor.Compose(texture, area);
          });
      if (drawn) {
        shown_frame = newest;
      }
      redraw = !drawn;
    }
    encoder.EncodeVideo(nv12.get(), index, output->TakeKeyFrameRequest());

    sound.Poll();
    if (microphone) {
      microphone->Poll();
    }
    const std::int64_t recorded =
        (Now() - origin - kSoundDelay) * kStreamSampleRate / kSecond;
    while (audio_position + audio_frame <= recorded) {
      std::fill(mix.begin(), mix.end(), 0.0f);
      sound.MixInto(audio_position, audio_frame, mix.data());
      if (microphone) {
        microphone->MixInto(audio_position, audio_frame, mix.data());
      }
      for (auto& sample : mix) {
        sample = std::clamp(sample, -1.0f, 1.0f);
      }
      encoder.EncodeAudio(mix.data(), audio_position);
      audio_position += audio_frame;
    }

    if (preview_wanted_.exchange(false)) {
      to_preview.Convert(*bgra, reduced.get());
      auto jpeg = EncodeJpeg(kPreviewWidth, kPreviewHeight,
                             static_cast<UINT>(reduced->linesize[0]),
                             reduced->data[0]);
      const std::lock_guard<std::mutex> lock(mutex_);
      preview_ = std::move(jpeg);
    }

    const auto now = Now();
    if (output->state() == StreamOutput::State::kFailed) {
      throw StreamError{output->error()};
    }
    {
      const std::lock_guard<std::mutex> lock(mutex_);
      status_.state = StateName(output->state());
      status_.dropped_frames = output->dropped_frames() + late_frames;
      status_.reconnects = output->reconnects();
      status_.sound = sound.available();
      status_.microphone = microphone && microphone->available();
      status_.minimized =
          settings_.window != nullptr && IsIconic(settings_.window);
      if (now - report_time >= kSecond) {
        const double seconds =
            static_cast<double>(now - report_time) / kSecond;
        const auto bytes = output->sent_bytes();
        const auto frames = output->sent_frames();
        status_.fps = static_cast<double>(frames - report_frames) / seconds;
        status_.bitrate_kbps =
            static_cast<double>(bytes - report_bytes) * 8 / 1000 / seconds;
        report_time = now;
        report_bytes = bytes;
        report_frames = frames;
      }
    }

    // Skip frames that are already in the past instead of falling behind.
    const auto due = (now - origin) * format.fps / kSecond;
    ++index;
    if (due > index) {
      if (output->state() == StreamOutput::State::kLive) {
        late_frames += due - index;
      }
      index = due;
    }
  }
}
