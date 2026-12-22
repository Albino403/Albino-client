#include "flutter_control_window.h"
#include <flutter/dart_project.h>
#include <flutter/standard_method_codec.h>
#include <exception>
#include <utility>

FlutterControlWindow::FlutterControlWindow(
    HWND owner, std::function<void(const char*)> command)
    : owner_(owner), command_(std::move(command)) {}

FlutterControlWindow::~FlutterControlWindow() { Destroy(); }

bool FlutterControlWindow::OnCreate() {
  flutter::DartProject project(L"data");
  project.set_dart_entrypoint("controlMain");
  const RECT frame = GetClientArea();
  controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right, frame.bottom, project);
  if (!controller_->engine() || !controller_->view()) return false;
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      controller_->engine()->messenger(), "albino/native",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    try {
      if (call.method_name() == "controlWindow.snapshot") {
        result->Success(flutter::EncodableValue(snapshot_));
      } else if (call.method_name() == "controlWindow.command") {
        const auto* value = call.arguments();
        const auto* command = value ? std::get_if<std::string>(value) : nullptr;
        if (!command || (*command != "pauseToggle" && *command != "original" &&
                         *command != "stop" && *command != "windowClosed")) {
          result->Error("invalid_control_command", "Unsupported command.");
          return;
        }
        if (*command == "windowClosed") Hide();
        command_(command->c_str());
        result->Success();
      } else if (call.method_name() == "controlWindow.drag") {
        ReleaseCapture();
        PostMessage(GetHandle(), WM_NCLBUTTONDOWN, HTCAPTION, 0);
        result->Success();
      } else {
        result->NotImplemented();
      }
    } catch (const std::exception&) {
      result->Error("control_window_failed", "Control window operation failed.");
    } catch (...) {
      result->Error("control_window_failed", "Control window operation failed.");
    }
  });
  SetChildContent(controller_->view()->GetNativeWindow());
  return true;
}

bool FlutterControlWindow::Show() {
  if (!GetHandle()) {
    const HWND previous = GetForegroundWindow();
    if (!Create(L"Albino Controls", Point(0, 0), Size(360, 464))) {
      Destroy();
      return false;
    }
    SetQuitOnClose(false);
    SetWindowLongPtr(GetHandle(), GWL_STYLE, WS_POPUP | WS_BORDER);
    SetWindowLongPtr(GetHandle(), GWL_EXSTYLE, WS_EX_TOOLWINDOW | WS_EX_TOPMOST);
    SetWindowLongPtr(GetHandle(), GWLP_HWNDPARENT,
                     reinterpret_cast<LONG_PTR>(owner_));
    const UINT dpi = GetDpiForWindow(owner_);
    const int width = MulDiv(360, dpi, 96);
    const int height = MulDiv(464, dpi, 96);
    MONITORINFO monitor{sizeof(monitor)};
    GetMonitorInfo(MonitorFromWindow(owner_, MONITOR_DEFAULTTONEAREST), &monitor);
    SetWindowPos(GetHandle(), HWND_TOPMOST, monitor.rcWork.right - width - 20,
                 monitor.rcWork.top + 40, width, height,
                 SWP_FRAMECHANGED | SWP_NOACTIVATE);
    if (previous && GetForegroundWindow() != previous) SetForegroundWindow(previous);
  }
  ShowWindow(GetHandle(), SW_SHOWNOACTIVATE);
  controller_->ForceRedraw();
  return true;
}

void FlutterControlWindow::Hide() {
  if (GetHandle()) ShowWindow(GetHandle(), SW_HIDE);
}

bool FlutterControlWindow::SetState(const std::string& state) {
  return state == "idle" || state == "running" || state == "paused" ||
         state == "stopped" || state == "error";
}

bool FlutterControlWindow::Sync(const flutter::EncodableValue* value) {
  const auto* map = value ? std::get_if<flutter::EncodableMap>(value) : nullptr;
  if (!map) return false;
  snapshot_ = *map;
  // A new Dart owner may restart its local sequence (for example diagnostics).
  snapshot_[flutter::EncodableValue("revision")] = flutter::EncodableValue(++revision_);
  if (channel_) channel_->InvokeMethod("controlWindow.state",
      std::make_unique<flutter::EncodableValue>(snapshot_));
  return true;
}

void FlutterControlWindow::OnDestroy() {
  if (channel_) channel_->SetMethodCallHandler(nullptr);
  channel_.reset();
  controller_.reset();
}

LRESULT FlutterControlWindow::MessageHandler(HWND window, UINT message,
    WPARAM wparam, LPARAM lparam) noexcept {
  if (message == WM_CLOSE) {
    Hide();
    try { command_("windowClosed"); } catch (...) {}
    return 0;
  }
  if (controller_) {
    const auto result = controller_->HandleTopLevelWindowProc(
        window, message, wparam, lparam);
    if (result) return *result;
  }
  return Win32Window::MessageHandler(window, message, wparam, lparam);
}
