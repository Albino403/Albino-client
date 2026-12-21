#include "native_channel.h"

#include <flutter/standard_method_codec.h>

#include <exception>
#include <string>
#include <utility>

#include "capture_target_handler.h"
#include "platform_handler.h"

namespace {

constexpr char kChannelName[] = "albino/native";
constexpr char kAudioMethodPrefix[] = "audio.";
constexpr char kCaptureMethodPrefix[] = "capture.";
constexpr char kPlatformMethodPrefix[] = "platform.";

bool StartsWith(const std::string& value, const std::string& prefix) {
  return value.rfind(prefix, 0) == 0;
}

}  // namespace

NativeChannel::NativeChannel(flutter::BinaryMessenger* messenger)
    : channel_(
          std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
              messenger, kChannelName,
              &flutter::StandardMethodCodec::GetInstance())) {
  channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        HandleMethodCall(call, std::move(result));
      });
}

NativeChannel::~NativeChannel() {
  channel_->SetMethodCallHandler(nullptr);
}

void NativeChannel::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& method_call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  try {
    if (StartsWith(method_call.method_name(), "overlay.")) {
      overlay_handler_.HandleMethodCall(method_call, result.get());
      return;
    }
    if (StartsWith(method_call.method_name(), kPlatformMethodPrefix)) {
      platform_handler::HandleMethodCall(method_call, result.get());
      return;
    }
    if (StartsWith(method_call.method_name(), kAudioMethodPrefix)) {
      audio_handler_.HandleMethodCall(method_call, result.get());
      return;
    }
    if (method_call.method_name() ==
        capture_target_handler::kListTargetsMethod) {
      capture_target_handler::HandleMethodCall(method_call, result.get());
      return;
    }
    if (StartsWith(method_call.method_name(), kCaptureMethodPrefix)) {
      capture_session_handler_.HandleMethodCall(method_call, result.get());
      return;
    }

    result->NotImplemented();
  } catch (const std::exception& error) {
    result->Error("native_error", error.what());
  } catch (...) {
    result->Error("native_error", "An unknown native error occurred.");
  }
}
