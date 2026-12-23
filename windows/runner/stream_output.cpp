#include "stream_output.h"

#include <algorithm>
#include <utility>

namespace {

constexpr char kConnectFailed[] = "stream_connect_failed";
constexpr char kRejected[] = "stream_rejected";
constexpr char kNetworkLost[] = "stream_network_lost";

constexpr std::chrono::seconds kTimeout{10};
constexpr std::chrono::milliseconds kCloseTimeout{800};
constexpr std::chrono::seconds kRetryDelay{3};
constexpr int kMaxAttempts = 20;
// Platforms accept a wrong key first and hang up shortly after.
constexpr std::chrono::seconds kLiveAfter{2};
constexpr std::chrono::seconds kConfirmedAfter{10};
constexpr int kMaxUnconfirmedAttempts = 3;
// About 3 seconds of video and sound at 30 fps.
constexpr std::size_t kMaxQueued = 240;

// Splits "rtmp://host:port/app" into parts that libavformat understands.
std::string AppOf(const std::string& address) {
  const auto host = address.find("://");
  const auto path = host == std::string::npos
                        ? std::string::npos
                        : address.find('/', host + 3);
  return path == std::string::npos ? std::string() : address.substr(path + 1);
}

std::string WithoutTrailingSlash(std::string address) {
  while (!address.empty() && address.back() == '/') {
    address.pop_back();
  }
  return address;
}

FfmpegPtr<AVCodecParameters> ParametersOf(const AVCodecContext& codec) {
  FfmpegPtr<AVCodecParameters> parameters(avcodec_parameters_alloc());
  if (parameters) {
    avcodec_parameters_from_context(parameters.get(), &codec);
    parameters->codec_tag = 0;
  }
  return parameters;
}

}  // namespace

StreamOutput::StreamOutput(std::string address, std::string key,
                           const AVCodecContext& video,
                           const AVCodecContext& audio)
    : address_(WithoutTrailingSlash(std::move(address))),
      key_(std::move(key)),
      video_parameters_(ParametersOf(video)),
      audio_parameters_(ParametersOf(audio)),
      video_time_base_(video.time_base),
      audio_time_base_(audio.time_base) {
  thread_ = std::thread([this] { Run(); });
}

StreamOutput::~StreamOutput() {
  {
    const std::lock_guard<std::mutex> lock(mutex_);
    stopping_ = true;
  }
  changed_.notify_all();
  thread_.join();
}

int StreamOutput::Interrupted(void* self) {
  const auto* output = static_cast<StreamOutput*>(self);
  return (output->stopping_ && !output->closing_) ||
         Clock::now() > output->deadline_;
}

void StreamOutput::Push(const AVPacket* packet, bool video) {
  const std::lock_guard<std::mutex> lock(mutex_);
  if (!accepting_) {
    return;
  }
  const bool key_frame = video && (packet->flags & AV_PKT_FLAG_KEY) != 0;
  if (!waiting_for_key_ && queue_.size() >= kMaxQueued) {
    // The connection is too slow. Skip ahead instead of falling behind.
    dropped_frames_ += std::count_if(
        queue_.begin(), queue_.end(),
        [](const Queued& queued) { return queued.video; });
    queue_.clear();
    waiting_for_key_ = true;
    key_frame_wanted_ = true;
  }
  if (waiting_for_key_ && !key_frame) {
    if (video) {
      ++dropped_frames_;
    }
    return;
  }
  FfmpegPtr<AVPacket> copy(av_packet_clone(packet));
  if (!copy) {
    return;
  }
  waiting_for_key_ = false;
  queue_.push_back({std::move(copy), video});
  changed_.notify_all();
}

void StreamOutput::Run() {
  int attempts = 0;
  while (!stopping_) {
    const char* error = Connect();
    if (error == nullptr) {
      const auto connected_at = Clock::now();
      Send();
      Disconnect();
      if (stopping_) {
        return;
      }
      if (Clock::now() - connected_at >= kConfirmedAfter) {
        attempts = 0;
      }
    } else {
      Disconnect();
      if (stopping_) {
        return;
      }
      // Nothing was ever sent, so waiting would not help.
      if (sent_frames_ == 0) {
        Fail(error);
        return;
      }
    }
    if (++attempts >= (confirmed_ ? kMaxAttempts : kMaxUnconfirmedAttempts)) {
      Fail(confirmed_ ? kNetworkLost : kRejected);
      return;
    }
    state_ = confirmed_ ? State::kReconnecting : State::kConnecting;
    std::unique_lock<std::mutex> lock(mutex_);
    changed_.wait_for(lock, kRetryDelay, [this] { return stopping_.load(); });
    lock.unlock();
    if (!stopping_) {
      ++reconnects_;
    }
  }
}

void StreamOutput::Fail(const char* code) {
  error_ = code;
  state_ = State::kFailed;
}

bool StreamOutput::ServerReachable() {
  char host[256]{};
  int port = -1;
  av_url_split(nullptr, 0, nullptr, 0, host, sizeof(host), &port, nullptr, 0,
               address_.c_str());
  if (port < 0) {
    port = address_.rfind("rtmps", 0) == 0 ? 443 : 1935;
  }
  const std::string url =
      "tcp://" + std::string(host) + ":" + std::to_string(port);
  const AVIOInterruptCB interrupt{&StreamOutput::Interrupted, this};
  AVIOContext* io = nullptr;
  if (avio_open2(&io, url.c_str(), AVIO_FLAG_WRITE, &interrupt, nullptr) < 0) {
    return false;
  }
  avio_closep(&io);
  return true;
}

const char* StreamOutput::Connect() {
  closing_ = false;
  first_time_ = AV_NOPTS_VALUE;
  if (!video_parameters_ || !audio_parameters_) {
    return kConnectFailed;
  }
  if (avformat_alloc_output_context2(&output_, nullptr, "flv", nullptr) < 0) {
    return kConnectFailed;
  }
  output_->interrupt_callback = {&StreamOutput::Interrupted, this};
  for (const auto* parameters :
       {video_parameters_.get(), audio_parameters_.get()}) {
    AVStream* stream = avformat_new_stream(output_, nullptr);
    if (stream == nullptr ||
        avcodec_parameters_copy(stream->codecpar, parameters) < 0) {
      return kConnectFailed;
    }
  }

  AVDictionary* options = nullptr;
  av_dict_set(&options, "rtmp_app", AppOf(address_).c_str(), 0);
  av_dict_set(&options, "rtmp_playpath", key_.c_str(), 0);
  av_dict_set(&options, "rtmp_tcurl", address_.c_str(), 0);
  av_dict_set(&options, "tcp_nodelay", "1", 0);
  deadline_ = Clock::now() + kTimeout;
  const int opened = avio_open2(&output_->pb, address_.c_str(), AVIO_FLAG_WRITE,
                                &output_->interrupt_callback, &options);
  av_dict_free(&options);
  if (opened < 0) {
    // The RTMP client reports the same errors for a bad network and a bad key.
    deadline_ = Clock::now() + kTimeout;
    return ServerReachable() ? kRejected : kConnectFailed;
  }
  av_dict_set(&options, "flvflags", "no_duration_filesize", 0);
  const int written = avformat_write_header(output_, &options);
  av_dict_free(&options);
  if (written < 0) {
    return kRejected;
  }
  return nullptr;
}

void StreamOutput::Send() {
  {
    const std::lock_guard<std::mutex> lock(mutex_);
    queue_.clear();
    accepting_ = true;
    waiting_for_key_ = true;
  }
  key_frame_wanted_ = true;
  const auto started = Clock::now();
  while (true) {
    Queued next;
    {
      std::unique_lock<std::mutex> lock(mutex_);
      changed_.wait(lock,
                    [this] { return stopping_.load() || !queue_.empty(); });
      if (stopping_) {
        break;
      }
      next = std::move(queue_.front());
      queue_.pop_front();
    }
    if (!Write(std::move(next))) {
      break;
    }
    const auto elapsed = Clock::now() - started;
    if (confirmed_ || elapsed >= kLiveAfter) {
      state_ = State::kLive;
    }
    if (elapsed >= kConfirmedAfter) {
      confirmed_ = true;
    }
  }
  const std::lock_guard<std::mutex> lock(mutex_);
  accepting_ = false;
  queue_.clear();
}

bool StreamOutput::Write(Queued queued) {
  AVPacket* packet = queued.packet.get();
  const AVRational from = queued.video ? video_time_base_ : audio_time_base_;
  if (first_time_ == AV_NOPTS_VALUE) {
    first_time_ = av_rescale_q(packet->dts, from, {1, AV_TIME_BASE});
  }
  const auto offset = av_rescale_q(first_time_, {1, AV_TIME_BASE}, from);
  packet->pts -= offset;
  packet->dts -= offset;
  if (packet->dts < 0) {
    // Sound from before the first picture.
    return true;
  }
  const AVStream* stream = output_->streams[queued.video ? 0 : 1];
  av_packet_rescale_ts(packet, from, stream->time_base);
  packet->stream_index = stream->index;
  packet->pos = -1;
  const int size = packet->size;
  deadline_ = Clock::now() + kTimeout;
  if (av_interleaved_write_frame(output_, packet) < 0 ||
      output_->pb->error < 0) {
    return false;
  }
  sent_bytes_ += size;
  if (queued.video) {
    ++sent_frames_;
  }
  return true;
}

void StreamOutput::Disconnect() {
  if (output_ == nullptr) {
    return;
  }
  if (output_->pb != nullptr) {
    // Tells the platform that the broadcast ended.
    closing_ = true;
    deadline_ = Clock::now() + kCloseTimeout;
    if (stopping_ && first_time_ != AV_NOPTS_VALUE) {
      av_write_trailer(output_);
    }
    avio_closep(&output_->pb);
  }
  avformat_free_context(output_);
  output_ = nullptr;
}
