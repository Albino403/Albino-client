#ifndef RUNNER_NATIVE_CHANNEL_H_
#define RUNNER_NATIVE_CHANNEL_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_call.h>
#include <flutter/method_channel.h>
#include <flutter/method_result.h>

#include <memory>
#include "overlay_handler.h"
#include "hotkey_handler.h"
#include "flutter_control_window.h"

#include "audio_handler.h"
#include "caption_handler.h"
#include "capture_session_handler.h"
#include "speech_handler.h"
#include "stream_handler.h"

class NativeChannel {
 public:
  NativeChannel(flutter::BinaryMessenger* messenger, HWND owner);
  ~NativeChannel();
  bool HandleHotkey(WPARAM id);
  void OwnerResized() { control_window_.OwnerResized(); }
  void SendControlCommand(const char* command);

  NativeChannel(const NativeChannel&) = delete;
  NativeChannel& operator=(const NativeChannel&) = delete;

 private:
  OverlayHandler overlay_handler_;
  HotkeyHandler hotkey_handler_;
  FlutterControlWindow control_window_;
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& method_call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  AudioHandler audio_handler_;
  CaptionHandler caption_handler_;
  CaptureSessionHandler capture_session_handler_;
  SpeechHandler speech_handler_;
  StreamHandler stream_handler_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_NATIVE_CHANNEL_H_
