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
  bool AttachMonitor(HMONITOR monitor);
  bool HasTarget() const { return target_ != nullptr || monitor_ != nullptr; }
  void TargetClosed();
  void UpdateTarget();
  void Paint(HWND window);
  // Shows the latest frame and style in the mode that they need.
  void Redraw();
  bool SetTranslucent(bool translucent);
  bool PresentTranslucent();
  flutter::EncodableValue Status() const;

  HWND window_ = nullptr;
  // At most one of the two is set.
  HWND target_ = nullptr;
  HMONITOR monitor_ = nullptr;
  DWORD target_pid_ = 0;
  DWORD target_tid_ = 0;
  bool tracking_ = false;
  bool requested_visible_ = false;
  bool visible_ = false;
  bool exclusive_fullscreen_ = false;
  // Drawn by UpdateLayeredWindow instead of WM_PAINT and the color key.
  bool translucent_ = false;
  bool translucent_failed_ = false;
  RECT bounds_{};
  UINT dpi_ = 96;
  const char* state_ = "idle";
  OverlayRenderer renderer_;
};
#endif
