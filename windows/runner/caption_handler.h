#ifndef RUNNER_CAPTION_HANDLER_H_
#define RUNNER_CAPTION_HANDLER_H_

#include <windows.h>
#include <flutter/encodable_value.h>
#include <flutter/method_call.h>
#include <flutter/method_result.h>

#include <string>

// Shows one caption near the bottom of a video, above other programs. The
// window lets every click through and exists only while a caption is shown.
class CaptionHandler {
 public:
  CaptionHandler() = default;
  ~CaptionHandler();

  CaptionHandler(const CaptionHandler&) = delete;
  CaptionHandler& operator=(const CaptionHandler&) = delete;

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      flutter::MethodResult<flutter::EncodableValue>* result);

 private:
  static LRESULT CALLBACK WindowProc(HWND window, UINT message, WPARAM wparam,
                                     LPARAM lparam);
  bool Show();
  void Hide();
  // The target window, or the monitor of the program in use without one.
  bool FindArea(RECT* area);
  // Sizes the window to the text and places it. Does nothing when neither the
  // text nor the area has changed.
  bool Place(bool text_changed);
  void Paint(HWND window) const;

  HWND window_ = nullptr;
  HWND target_ = nullptr;
  HMONITOR monitor_ = nullptr;
  RECT area_{};
  int font_size_ = 0;
  // The second language, or empty. Drawn above |text_|.
  std::wstring original_;
  std::wstring text_;
};

#endif  // RUNNER_CAPTION_HANDLER_H_
