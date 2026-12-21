#ifndef RUNNER_OVERLAY_HANDLER_H_
#define RUNNER_OVERLAY_HANDLER_H_

#include <windows.h>
#include <flutter/method_call.h>
#include <flutter/method_result.h>
#include <flutter/encodable_value.h>

class OverlayHandler {
 public:
  ~OverlayHandler();
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      flutter::MethodResult<flutter::EncodableValue>* result);
 private:
  HWND window_ = nullptr;
};
#endif
