#include "audio_handler.h"

#include <cstdint>

#include "audio_session.h"

namespace {

using flutter::EncodableValue;

constexpr char kStartMethod[] = "audio.start";
constexpr char kReadMethod[] = "audio.read";
constexpr char kStopMethod[] = "audio.stop";

const char* ErrorCodeFor(HRESULT error) {
  if (error == HRESULT_FROM_WIN32(ERROR_NOT_FOUND)) {
    return "audio_unsupported";
  }
  if (error == AUDCLNT_E_DEVICE_INVALIDATED ||
      error == AUDCLNT_E_RESOURCES_INVALIDATED ||
      error == AUDCLNT_E_SERVICE_NOT_RUNNING) {
    return "audio_device_lost";
  }
  return "audio_failed";
}

}  // namespace

AudioHandler::AudioHandler() = default;

AudioHandler::~AudioHandler() = default;

void AudioHandler::HandleMethodCall(
    const flutter::MethodCall<EncodableValue>& method_call,
    flutter::MethodResult<EncodableValue>* result) {
  const auto& method = method_call.method_name();
  try {
    if (method == kStartMethod) {
      session_.reset();
      session_ = std::make_unique<AudioSession>();
      result->Success();
    } else if (method == kReadMethod) {
      if (!session_) {
        result->Error("audio_not_started", "Start an audio session first.");
        return;
      }
      result->Success(EncodableValue(session_->Read()));
    } else if (method == kStopMethod) {
      session_.reset();
      result->Success();
    } else {
      result->NotImplemented();
    }
  } catch (const winrt::hresult_error& error) {
    session_.reset();
    result->Error(ErrorCodeFor(error.code()), "Windows audio capture failed.",
                  EncodableValue(static_cast<std::int64_t>(error.code())));
  }
}
