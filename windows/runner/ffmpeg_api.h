#ifndef RUNNER_FFMPEG_API_H_
#define RUNNER_FFMPEG_API_H_

#pragma warning(push, 0)
#pragma warning(disable : 4244 4245 4100 4127 4996)
extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/avutil.h>
#include <libavutil/channel_layout.h>
#include <libavutil/opt.h>
#include <libswscale/swscale.h>
}
#pragma warning(pop)

#include <memory>

struct FfmpegDeleter {
  void operator()(AVCodecContext* value) const { avcodec_free_context(&value); }
  void operator()(AVCodecParameters* value) const {
    avcodec_parameters_free(&value);
  }
  void operator()(AVFrame* value) const { av_frame_free(&value); }
  void operator()(AVPacket* value) const { av_packet_free(&value); }
  void operator()(SwsContext* value) const { sws_freeContext(value); }
};

template <typename T>
using FfmpegPtr = std::unique_ptr<T, FfmpegDeleter>;

#endif  // RUNNER_FFMPEG_API_H_
