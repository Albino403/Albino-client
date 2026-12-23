#include "stream_encoder.h"

#include <utility>

#include "stream_audio.h"

namespace {

constexpr char kNoEncoder[] = "stream_no_encoder";
constexpr char kEncoderFailed[] = "stream_encoder_failed";
constexpr int kAudioBitrate = 160'000;
// YouTube asks for at most 4 seconds.
constexpr int kKeyFrameSeconds = 2;

struct VideoEncoder {
  const char* name;
  // Encoder options as "key=value:key=value".
  const char* options;
};

// The first one that opens is used. All of them run on the GPU; the last one
// goes through Windows when a vendor library is missing.
constexpr VideoEncoder kVideoEncoders[] = {
    {"h264_nvenc", "preset=p4:rc=cbr:forced-idr=1"},
    {"h264_qsv", "preset=medium:forced_idr=1"},
    {"h264_amf", "usage=transcoding:quality=balanced:rc=cbr:forced_idr=1"},
    {"h264_mf", "rate_control=cbr:hw_encoding=1"},
};

}  // namespace

StreamEncoder::StreamEncoder(const StreamVideoFormat& format, Sink sink)
    : sink_(std::move(sink)), packet_(av_packet_alloc()) {
  if (!packet_) {
    throw StreamError{kEncoderFailed};
  }
  OpenVideo(format);
  OpenAudio();
}

void StreamEncoder::OpenVideo(const StreamVideoFormat& format) {
  for (const auto& candidate : kVideoEncoders) {
    const AVCodec* codec = avcodec_find_encoder_by_name(candidate.name);
    if (codec == nullptr) {
      continue;
    }
    FfmpegPtr<AVCodecContext> context(avcodec_alloc_context3(codec));
    if (!context) {
      continue;
    }
    const std::int64_t bitrate =
        static_cast<std::int64_t>(format.bitrate_kbps) * 1000;
    context->width = format.width;
    context->height = format.height;
    context->time_base = {1, format.fps};
    context->framerate = {format.fps, 1};
    context->pix_fmt = AV_PIX_FMT_NV12;
    context->bit_rate = bitrate;
    context->rc_max_rate = bitrate;
    context->rc_buffer_size = static_cast<int>(bitrate * 2);
    context->gop_size = format.fps * kKeyFrameSeconds;
    context->max_b_frames = 0;
    context->profile = AV_PROFILE_H264_HIGH;
    context->color_range = AVCOL_RANGE_MPEG;
    context->colorspace = AVCOL_SPC_BT709;
    context->color_primaries = AVCOL_PRI_BT709;
    context->color_trc = AVCOL_TRC_BT709;
    context->flags |= AV_CODEC_FLAG_GLOBAL_HEADER;
    AVDictionary* options = nullptr;
    av_dict_parse_string(&options, candidate.options, "=", ":", 0);
    const int result = avcodec_open2(context.get(), codec, &options);
    av_dict_free(&options);
    if (result >= 0) {
      video_ = std::move(context);
      return;
    }
  }
  throw StreamError{kNoEncoder};
}

void StreamEncoder::OpenAudio() {
  const AVCodec* codec = avcodec_find_encoder(AV_CODEC_ID_AAC);
  audio_.reset(codec == nullptr ? nullptr : avcodec_alloc_context3(codec));
  audio_frame_.reset(av_frame_alloc());
  if (!audio_ || !audio_frame_) {
    throw StreamError{kNoEncoder};
  }
  audio_->sample_rate = kStreamSampleRate;
  audio_->sample_fmt = AV_SAMPLE_FMT_FLTP;
  audio_->time_base = {1, kStreamSampleRate};
  audio_->bit_rate = kAudioBitrate;
  audio_->flags |= AV_CODEC_FLAG_GLOBAL_HEADER;
  av_channel_layout_default(&audio_->ch_layout, kStreamChannels);
  if (avcodec_open2(audio_.get(), codec, nullptr) < 0) {
    throw StreamError{kNoEncoder};
  }
  audio_frame_->format = audio_->sample_fmt;
  audio_frame_->sample_rate = kStreamSampleRate;
  audio_frame_->nb_samples = audio_->frame_size;
  if (av_channel_layout_copy(&audio_frame_->ch_layout, &audio_->ch_layout) <
          0 ||
      av_frame_get_buffer(audio_frame_.get(), 0) < 0) {
    throw StreamError{kEncoderFailed};
  }
}

void StreamEncoder::EncodeVideo(AVFrame* nv12, std::int64_t index,
                                bool key_frame) {
  nv12->pts = index;
  nv12->pict_type = key_frame ? AV_PICTURE_TYPE_I : AV_PICTURE_TYPE_NONE;
  Encode(video_.get(), nv12, true);
}

void StreamEncoder::EncodeAudio(const float* samples, std::int64_t position) {
  if (av_frame_make_writable(audio_frame_.get()) < 0) {
    throw StreamError{kEncoderFailed};
  }
  for (int channel = 0; channel < kStreamChannels; ++channel) {
    auto* plane = reinterpret_cast<float*>(audio_frame_->data[channel]);
    for (int i = 0; i < audio_->frame_size; ++i) {
      plane[i] = samples[i * kStreamChannels + channel];
    }
  }
  audio_frame_->pts = position;
  Encode(audio_.get(), audio_frame_.get(), false);
}

void StreamEncoder::Encode(AVCodecContext* codec, const AVFrame* frame,
                           bool video) {
  int result = avcodec_send_frame(codec, frame);
  if (result < 0 && result != AVERROR(EAGAIN)) {
    throw StreamError{kEncoderFailed};
  }
  while ((result = avcodec_receive_packet(codec, packet_.get())) >= 0) {
    sink_(packet_.get(), video);
    av_packet_unref(packet_.get());
  }
  if (result != AVERROR(EAGAIN) && result != AVERROR_EOF) {
    throw StreamError{kEncoderFailed};
  }
}
