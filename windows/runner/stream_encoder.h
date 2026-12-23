#ifndef RUNNER_STREAM_ENCODER_H_
#define RUNNER_STREAM_ENCODER_H_

#include <cstdint>
#include <functional>

#include "ffmpeg_api.h"

// A failure with a stable code for Dart. Never contains the stream address.
struct StreamError {
  const char* code;
};

struct StreamVideoFormat {
  int width = 0;
  int height = 0;
  int fps = 0;
  int bitrate_kbps = 0;
};

// Encodes H.264 on the GPU, and AAC. Throws StreamError.
class StreamEncoder {
 public:
  using Sink = std::function<void(AVPacket* packet, bool video)>;

  StreamEncoder(const StreamVideoFormat& format, Sink sink);

  const AVCodecContext& video() const { return *video_; }
  const AVCodecContext& audio() const { return *audio_; }
  int audio_frame_size() const { return audio_->frame_size; }

  // |index| counts frames at the configured rate.
  void EncodeVideo(AVFrame* nv12, std::int64_t index, bool key_frame);

  // |samples| holds audio_frame_size() interleaved stereo samples.
  void EncodeAudio(const float* samples, std::int64_t position);

 private:
  void OpenVideo(const StreamVideoFormat& format);
  void OpenAudio();
  void Encode(AVCodecContext* codec, const AVFrame* frame, bool video);

  Sink sink_;
  FfmpegPtr<AVCodecContext> video_;
  FfmpegPtr<AVCodecContext> audio_;
  FfmpegPtr<AVFrame> audio_frame_;
  FfmpegPtr<AVPacket> packet_;
};

#endif  // RUNNER_STREAM_ENCODER_H_
