#ifndef RUNNER_CONTROL_WINDOW_H_
#define RUNNER_CONTROL_WINDOW_H_

#include <windows.h>

#include <functional>
#include <string>
#include <utility>
#include <vector>

// A clickable, non-activating tool window. Commands are handled by Dart.
class ControlWindow {
 public:
  explicit ControlWindow(std::function<void(const char*)> command)
      : command_(std::move(command)) {}
  ~ControlWindow();
  bool Show();
  void Hide();
  bool SetState(const std::string& state);

 private:
  static LRESULT CALLBACK WindowProc(HWND window, UINT message, WPARAM wparam, LPARAM lparam);
  void Layout(UINT dpi);
  bool Create();
  HWND window_ = nullptr;
  HWND label_ = nullptr;
  HFONT font_ = nullptr;
  std::vector<HWND> buttons_;
  std::function<void(const char*)> command_;
  std::wstring state_ = L"\uc0c1\ud0dc: idle";
};

#endif  // RUNNER_CONTROL_WINDOW_H_
