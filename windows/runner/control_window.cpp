#include "control_window.h"

#include <array>

namespace {
constexpr wchar_t kClass[] = L"AlbinoControlWindow";
constexpr std::array<const wchar_t*, 5> kLabels = {
    L"\uc2dc\uc791", L"\uc77c\uc2dc\uc815\uc9c0 / \uc7ac\uac1c", L"\uc6d0\ubcf8", L"\ud45c\uc2dc", L"\uc885\ub8cc"};
constexpr std::array<const char*, 5> kCommands = {
    "start", "pauseToggle", "original", "visibility", "stop"};
}  // namespace

ControlWindow::~ControlWindow() {
  if (window_) DestroyWindow(window_);
  if (font_) DeleteObject(font_);
}

LRESULT CALLBACK ControlWindow::WindowProc(HWND window, UINT message, WPARAM wparam, LPARAM lparam) {
  auto* self = reinterpret_cast<ControlWindow*>(GetWindowLongPtrW(window, GWLP_USERDATA));
  if (message == WM_NCCREATE) {
    self = static_cast<ControlWindow*>(reinterpret_cast<CREATESTRUCTW*>(lparam)->lpCreateParams);
    SetWindowLongPtrW(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
  }
  if (!self) return DefWindowProcW(window, message, wparam, lparam);
  switch (message) {
    case WM_MOUSEACTIVATE: return MA_NOACTIVATE;
    case WM_COMMAND: {
      const unsigned int id = LOWORD(wparam);
      if (HIWORD(wparam) == BN_CLICKED && id >= 100 && id < 100 + kCommands.size()) {
        self->command_(kCommands[id - 100]);
        return 0;
      }
      break;
    }
    case WM_CLOSE:
      self->Hide();
      self->command_("windowClosed");
      return 0;
    case WM_DPICHANGED: {
      const auto* rect = reinterpret_cast<RECT*>(lparam);
      SetWindowPos(window, nullptr, rect->left, rect->top, rect->right - rect->left,
          rect->bottom - rect->top, SWP_NOZORDER | SWP_NOACTIVATE);
      self->Layout(HIWORD(wparam));
      return 0;
    }
  }
  return DefWindowProcW(window, message, wparam, lparam);
}

bool ControlWindow::Create() {
  if (window_) return true;
  WNDCLASSW wc{};
  wc.lpfnWndProc = WindowProc;
  wc.hInstance = GetModuleHandleW(nullptr);
  wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
  wc.hbrBackground = reinterpret_cast<HBRUSH>(COLOR_WINDOW + 1);
  wc.lpszClassName = kClass;
  if (!RegisterClassW(&wc) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) return false;
  MONITORINFO monitor{sizeof(MONITORINFO)};
  const HMONITOR display = MonitorFromWindow(GetForegroundWindow(), MONITOR_DEFAULTTONEAREST);
  if (!GetMonitorInfoW(display, &monitor)) return false;
  window_ = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_TOPMOST | WS_EX_NOACTIVATE,
      kClass, L"Albino", WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU,
      monitor.rcWork.right - 340, monitor.rcWork.top + 40, 340, 150,
      nullptr, nullptr, wc.hInstance, this);
  if (!window_) return false;
  label_ = CreateWindowExW(0, L"STATIC", state_.c_str(), WS_CHILD | WS_VISIBLE,
      0, 0, 0, 0, window_, nullptr, wc.hInstance, nullptr);
  for (size_t i = 0; i < kLabels.size(); ++i) {
    HWND button = CreateWindowExW(0, L"BUTTON", kLabels[i], WS_CHILD | WS_VISIBLE | BS_PUSHBUTTON,
        0, 0, 0, 0, window_, reinterpret_cast<HMENU>(static_cast<INT_PTR>(100 + i)), wc.hInstance, nullptr);
    if (button) buttons_.push_back(button);
  }
  if (!label_ || buttons_.size() != kLabels.size()) {
    DestroyWindow(window_);
    window_ = nullptr;
    label_ = nullptr;
    buttons_.clear();
    return false;
  }
  const UINT dpi = GetDpiForWindow(window_);
  const int scale = dpi ? static_cast<int>(dpi) : 96;
  SetWindowPos(window_, HWND_TOPMOST, monitor.rcWork.right - MulDiv(350, scale, 96),
      monitor.rcWork.top + MulDiv(40, scale, 96), MulDiv(330, scale, 96),
      MulDiv(170, scale, 96), SWP_NOACTIVATE);
  Layout(scale);
  return true;
}

void ControlWindow::Layout(UINT dpi) {
  const auto px = [dpi](int value) { return MulDiv(value, static_cast<int>(dpi), 96); };
  HFONT next = CreateFontW(-px(14), 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE,
      DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, DEFAULT_QUALITY,
      DEFAULT_PITCH, L"Malgun Gothic");
  if (next) {
    SendMessageW(label_, WM_SETFONT, reinterpret_cast<WPARAM>(next), TRUE);
    for (HWND button : buttons_) SendMessageW(button, WM_SETFONT, reinterpret_cast<WPARAM>(next), TRUE);
    if (font_) DeleteObject(font_);
    font_ = next;
  }
  MoveWindow(label_, px(10), px(8), px(290), px(24), TRUE);
  for (size_t i = 0; i < buttons_.size(); ++i) {
    const int col = static_cast<int>(i % 3), row = static_cast<int>(i / 3);
    MoveWindow(buttons_[i], px(10 + col * 99), px(36 + row * 36), px(94), px(30), TRUE);
  }
}

bool ControlWindow::Show() {
  if (!Create()) return false;
  ShowWindow(window_, SW_SHOWNOACTIVATE);
  return true;
}

void ControlWindow::Hide() { if (window_) ShowWindow(window_, SW_HIDE); }

bool ControlWindow::SetState(const std::string& state) {
  if (state != "idle" && state != "running" && state != "paused" && state != "stopped" && state != "error") return false;
  state_ = L"\uc0c1\ud0dc: " + std::wstring(state.begin(), state.end());
  if (label_) SetWindowTextW(label_, state_.c_str());
  return true;
}
