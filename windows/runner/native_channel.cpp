#include "native_channel.h"

#include <flutter/standard_method_codec.h>

#include <exception>
#include <string>
#include <utility>

#include "capture_target_handler.h"
#include "platform_handler.h"
#include "server_token_handler.h"

namespace {

constexpr char kChannelName[] = "albino/native";
constexpr char kAudioMethodPrefix[] = "audio.";
constexpr char kCaptionMethodPrefix[] = "caption.";
constexpr char kCaptureMethodPrefix[] = "capture.";
constexpr char kPlatformMethodPrefix[] = "platform.";
constexpr char kServerTokenMethodPrefix[] = "serverToken.";
constexpr char kSpeechMethodPrefix[] = "speech.";
constexpr char kStreamMethodPrefix[] = "stream.";

bool StartsWith(const std::string& value, const std::string& prefix) {
  return value.rfind(prefix, 0) == 0;
}

}  // namespace

NativeChannel::NativeChannel(flutter::BinaryMessenger* messenger, HWND owner)
    : hotkey_handler_(owner), control_window_(owner, [this](const char* command) {
        SendControlCommand(command);
      }), channel_(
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

void NativeChannel::SendControlCommand(const char* command) {
  channel_->InvokeMethod("control.command",
      std::make_unique<flutter::EncodableValue>(std::string(command)));
}

bool NativeChannel::HandleHotkey(WPARAM id) {
  const char* command = hotkey_handler_.Command(id);
  if (!command) return false;
  SendControlCommand(command);
  return true;
}

void NativeChannel::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& method_call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  try {
    if (method_call.method_name() == "controlWindow.sync") {
      if (control_window_.Sync(method_call.arguments())) result->Success();
      else result->Error("invalid_control_state", "Invalid control snapshot.");
      return;
    }
    if (method_call.method_name() == "controlWindow.show") {
      if (control_window_.Show()) result->Success();
      else result->Error("control_window_failed", "Cannot create control window.");
      return;
    }
    if (method_call.method_name() == "controlWindow.hide") {
      control_window_.Hide();
      result->Success();
      return;
    }
    if (method_call.method_name() == "controlWindow.update") {
      const auto* value = method_call.arguments();
      const auto* state = value ? std::get_if<std::string>(value) : nullptr;
      if (state && control_window_.SetState(*state)) result->Success();
      else result->Error("invalid_control_state", "Invalid control state.");
      return;
    }
    if (method_call.method_name() == "hotkey.register") {
      if (hotkey_handler_.Register(method_call.arguments())) result->Success();
      else result->Error("hotkey_registration_failed", "Invalid or unavailable shortcuts.");
      return;
    }
    if (method_call.method_name() == "hotkey.unregister") {
      hotkey_handler_.Unregister();
      result->Success();
      return;
    }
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
    if (StartsWith(method_call.method_name(), kCaptionMethodPrefix)) {
      caption_handler_.HandleMethodCall(method_call, result.get());
      return;
    }
    if (StartsWith(method_call.method_name(), kServerTokenMethodPrefix)) {
      server_token_handler::HandleMethodCall(method_call, result.get());
      return;
    }
    if (StartsWith(method_call.method_name(), kSpeechMethodPrefix)) {
      speech_handler_.HandleMethodCall(method_call, result.get());
      return;
    }
    if (StartsWith(method_call.method_name(), kStreamMethodPrefix)) {
      stream_handler_.HandleMethodCall(method_call, result.get());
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
