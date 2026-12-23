#ifndef RUNNER_OVERLAY_HANDLER_H_
#define RUNNER_OVERLAY_HANDLER_H_

#include <windows.h>
#include <flutter/encodable_value.h>
#include <flutter/method_call.h>
#include <flutter/method_result.h>
#include "overlay_renderer.h"

class OverlayHandler {
 public:
  ~OverlayHandler();
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      flutter::MethodResult<flutter::EncodableValue>* result);

 private:
  static LRESULT CALLBACK WindowProc(HWND window, UINT message, WPARAM wparam,
                                     LPARAM lparam);
  bool CreateWindowIfNeeded();
  void StopTracking();
  void CloseWindow();
  bool Attach(HWND target);
  void UpdateTarget();
  void Paint(HWND window);
  flutter::EncodableValue Status() const;

  HWND window_ = nullptr;
  HWND target_ = nullptr;
  DWORD target_pid_ = 0;
  DWORD target_tid_ = 0;
  bool tracking_ = false;
  bool requested_visible_ = false;
  bool visible_ = false;
  bool exclusive_fullscreen_ = false;
  RECT bounds_{};
  UINT dpi_ = 96;
  const char* state_ = "idle";
  OverlayRenderer renderer_;
};
#endif
