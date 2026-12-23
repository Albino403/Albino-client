#ifndef RUNNER_FLUTTER_CONTROL_WINDOW_H_
#define RUNNER_FLUTTER_CONTROL_WINDOW_H_

#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/encodable_value.h>
#include <functional>
#include <memory>
#include <string>
#include "win32_window.h"

// Hosts only presentation. The main engine owns the translation session.
class FlutterControlWindow : public Win32Window {
 public:
  FlutterControlWindow(HWND owner, std::function<void(const char*)> command);
  ~FlutterControlWindow() override;
  bool Show();
  void Hide();
  // Moves away from the main window's controls after its bounds change.
  void OwnerResized();
  bool SetState(const std::string& state);
  bool Sync(const flutter::EncodableValue* value);

 protected:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT message, WPARAM wparam,
                         LPARAM lparam) noexcept override;

 private:
  void Place(UINT flags);
  // Switches between the full panel and the one-line bar.
  void SetCollapsed(bool collapsed);
  int height_ = 464;
  bool moved_ = false;
  HWND owner_;
  std::function<void(const char*)> command_;
  int64_t revision_ = 0;
  flutter::EncodableMap snapshot_;
  std::unique_ptr<flutter::FlutterViewController> controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};
#endif
