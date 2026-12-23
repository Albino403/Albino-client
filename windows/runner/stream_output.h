#ifndef RUNNER_STREAM_OUTPUT_H_
#define RUNNER_STREAM_OUTPUT_H_

#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <deque>
#include <mutex>
#include <string>
#include <thread>

#include "ffmpeg_api.h"

// Sends encoded packets to an RTMP(S) server on its own thread and connects
// again after a failure. The address and key never leave this class.
class StreamOutput {
 public:
  enum class State { kConnecting, kLive, kReconnecting, kFailed };

  StreamOutput(std::string address, std::string key,
               const AVCodecContext& video, const AVCodecContext& audio);
  // Ends the broadcast. Waits for about a second at most.
  ~StreamOutput();

  StreamOutput(const StreamOutput&) = delete;
  StreamOutput& operator=(const StreamOutput&) = delete;

  // Queues a copy of |packet|, whose times are in the encoder's time base.
  // Packets are dropped while there is no connection or it is too slow.
  void Push(const AVPacket* packet, bool video);

  // True once after a connection needs a fresh key frame.
  bool TakeKeyFrameRequest() { return key_frame_wanted_.exchange(false); }

  State state() const { return state_; }
  // A stable code once state() is kFailed.
  const char* error() const { return error_; }
  int reconnects() const { return reconnects_; }
  std::int64_t sent_bytes() const { return sent_bytes_; }
  std::int64_t sent_frames() const { return sent_frames_; }
  std::int64_t dropped_frames() const { return dropped_frames_; }

 private:
  using Clock = std::chrono::steady_clock;
  struct Queued {
    FfmpegPtr<AVPacket> packet;
    bool video;
  };

  static int Interrupted(void* self);
  void Run();
  // Returns nullptr, or why the server cannot be used.
  const char* Connect();
  void Send();
  bool Write(Queued queued);
  void Disconnect();
  void Fail(const char* code);
  bool ServerReachable();

  const std::string address_;
  const std::string key_;
  FfmpegPtr<AVCodecParameters> video_parameters_;
  FfmpegPtr<AVCodecParameters> audio_parameters_;
  const AVRational video_time_base_;
  const AVRational audio_time_base_;

  std::atomic<State> state_{State::kConnecting};
  std::atomic<const char*> error_{nullptr};
  std::atomic<int> reconnects_{0};
  std::atomic<std::int64_t> sent_bytes_{0};
  std::atomic<std::int64_t> sent_frames_{0};
  std::atomic<std::int64_t> dropped_frames_{0};
  std::atomic<bool> key_frame_wanted_{false};
  std::atomic<bool> stopping_{false};

  // Used by the sending thread only.
  AVFormatContext* output_ = nullptr;
  Clock::time_point deadline_{};
  bool closing_ = false;
  // Time of the first packet of this connection in AV_TIME_BASE units.
  std::int64_t first_time_ = AV_NOPTS_VALUE;
  bool confirmed_ = false;

  std::mutex mutex_;
  std::condition_variable changed_;
  // Guarded by |mutex_|.
  std::deque<Queued> queue_;
  bool accepting_ = false;
  bool waiting_for_key_ = false;

  std::thread thread_;
};

#endif  // RUNNER_STREAM_OUTPUT_H_
