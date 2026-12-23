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
                         *command != "speech" && *command != "stop" &&
                         *command != "moveUp" && *command != "moveDown" &&
                         *command != "moveLeft" && *command != "moveRight" &&
                         *command != "moveReset" &&
                         *command != "windowClosed")) {
          result->Error("invalid_control_command", "Unsupported command.");
          return;
        }
        if (*command == "windowClosed") Hide();
        command_(command->c_str());
        result->Success();
      } else if (call.method_name() == "controlWindow.collapse") {
        const auto* value = call.arguments();
        const auto* collapsed = value ? std::get_if<bool>(value) : nullptr;
        if (!collapsed) {
          result->Error("invalid_control_command", "Unsupported command.");
          return;
        }
        SetCollapsed(*collapsed);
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
    // Clicking a button must not take focus from the game: the overlay hides
    // while its target is inactive, and activation raises the owner window too.
    SetWindowLongPtr(GetHandle(), GWL_EXSTYLE,
                     WS_EX_TOOLWINDOW | WS_EX_TOPMOST | WS_EX_NOACTIVATE);
    SetWindowLongPtr(GetHandle(), GWLP_HWNDPARENT,
                     reinterpret_cast<LONG_PTR>(owner_));
    Place(SWP_FRAMECHANGED);
    if (previous && GetForegroundWindow() != previous) SetForegroundWindow(previous);
  }
  ShowWindow(GetHandle(), SW_SHOWNOACTIVATE);
  controller_->ForceRedraw();
  return true;
}

void FlutterControlWindow::OwnerResized() {
  // Keep a position the user picked by dragging.
  if (GetHandle() && !moved_ && !IsIconic(owner_)) Place(SWP_NOZORDER);
}

void FlutterControlWindow::Place(UINT flags) {
  const UINT dpi = GetDpiForWindow(owner_);
  const int width = MulDiv(360, dpi, 96);
  const int height = MulDiv(height_, dpi, 96);
  MONITORINFO monitor{sizeof(monitor)};
  GetMonitorInfo(MonitorFromWindow(owner_, MONITOR_DEFAULTTONEAREST), &monitor);
  // Sit beside the main window when there is room. Otherwise use a bottom
  // corner so the main window's own controls stay reachable.
  const RECT work = monitor.rcWork;
  RECT main{};
  GetWindowRect(owner_, &main);
  const int gap = MulDiv(12, dpi, 96);
  const int bottom = work.bottom - height - gap;
  int x = work.right - width - gap;
  int y = bottom;
  if (main.right + gap + width <= work.right) {
    x = main.right + gap;
    y = main.top < work.top ? work.top : (main.top > bottom ? bottom : main.top);
  } else if (bottom >= main.top + MulDiv(400, dpi, 96)) {
    // Below the sidebar menu, which ends about 400 logical pixels down.
    x = (main.left < work.left ? work.left : main.left) + gap;
  }
  SetWindowPos(GetHandle(), HWND_TOPMOST, x, y, width, height,
               SWP_NOACTIVATE | flags);
}

void FlutterControlWindow::SetCollapsed(bool collapsed) {
  height_ = collapsed ? 56 : 464;
  if (!GetHandle()) return;
  if (!moved_) {
    Place(SWP_NOZORDER);
    return;
  }
  // Keep the picked position, but never expand past the work area.
  RECT bounds{};
  GetWindowRect(GetHandle(), &bounds);
  const int height = MulDiv(height_, GetDpiForWindow(GetHandle()), 96);
  MONITORINFO monitor{sizeof(monitor)};
  GetMonitorInfo(MonitorFromWindow(GetHandle(), MONITOR_DEFAULTTONEAREST),
                 &monitor);
  int y = bounds.top;
  if (y + height > monitor.rcWork.bottom) y = monitor.rcWork.bottom - height;
  if (y < monitor.rcWork.top) y = monitor.rcWork.top;
  SetWindowPos(GetHandle(), nullptr, bounds.left, y,
               bounds.right - bounds.left, height,
               SWP_NOZORDER | SWP_NOACTIVATE);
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
  if (message == WM_MOUSEACTIVATE) return MA_NOACTIVATE;
  if (message == WM_MOVING) moved_ = true;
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
