#ifndef RUNNER_STREAM_SESSION_H_
#define RUNNER_STREAM_SESSION_H_

#include <Windows.h>

#include <atomic>
#include <cstdint>
#include <mutex>
#include <optional>
#include <string>
#include <thread>
#include <vector>

#include "stream_compositor.h"
#include "stream_encoder.h"

struct StreamSettings {
  HWND window = nullptr;
  HMONITOR monitor = nullptr;
  StreamVideoFormat format;
  bool microphone = false;
  std::string address;
  std::string key;
};

struct StreamStatus {
  // "connecting", "live", "reconnecting" or "failed".
  const char* state = "connecting";
  // A stable code when the state is "failed".
  const char* error = nullptr;
  double fps = 0;
  double bitrate_kbps = 0;
  std::int64_t dropped_frames = 0;
  int reconnects = 0;
  // Whether each device is being recorded now.
  bool sound = true;
  bool microphone = false;
  // The window sends no new picture while it is minimized.
  bool minimized = false;
};

// One broadcast. Captures, encodes and sends on its own threads, separately
// from the capture used for translation.
class StreamSession {
 public:
  explicit StreamSession(StreamSettings settings);
  // Ends the broadcast and releases everything. Can take about a second.
  ~StreamSession();

  StreamSession(const StreamSession&) = delete;
  StreamSession& operator=(const StreamSession&) = delete;

  bool captures_monitor() const { return settings_.monitor != nullptr; }

  StreamStatus status() const;
  void SetCaptions(StreamCaptions captions);

  // Returns a small JPEG of the picture that viewers get, or nothing before
  // the first one. Each call asks for a newer picture.
  std::vector<std::uint8_t> TakePreview();

 private:
  void Run();
  void Broadcast();
  void Fail(const char* code);

  StreamSettings settings_;
  std::atomic<bool> stopping_{false};
  std::atomic<bool> preview_wanted_{false};

  mutable std::mutex mutex_;
  // Guarded by |mutex_|.
  StreamStatus status_;
  std::optional<StreamCaptions> new_captions_;
  std::vector<std::uint8_t> preview_;

  std::thread thread_;
};

#endif  // RUNNER_STREAM_SESSION_H_
