#include "overlay_handler.h"

#include <shellapi.h>

#include <cerrno>
#include <cstdlib>
#include <cstdint>
#include <limits>
#include <string>

#ifndef WDA_EXCLUDEFROMCAPTURE
#define WDA_EXCLUDEFROMCAPTURE 0x00000011
#endif

namespace {
constexpr wchar_t kClassName[] = L"AlbinoOverlayPoc";
constexpr COLORREF kTransparent = RGB(255, 0, 255);
constexpr UINT_PTR kTrackingTimer = 1;
constexpr UINT kTrackingIntervalMs = 250;

bool ParseWindow(const flutter::EncodableValue* value, HWND* window) {
  if (!value) return false;
  const auto* text = std::get_if<std::string>(value);
  if (!text || text->empty() || text->find_first_of("+- \t\r\n") != std::string::npos)
    return false;
  errno = 0;
  char* end = nullptr;
  const bool hex = text->size() > 2 && (*text)[0] == '0' &&
      ((*text)[1] == 'x' || (*text)[1] == 'X');
  const auto number = std::strtoull(text->c_str(), &end, hex ? 16 : 10);
  if (errno == ERANGE || !end || end == text->c_str() || *end != '\0' || number == 0 ||
      number > (std::numeric_limits<uintptr_t>::max)()) return false;
  *window = reinterpret_cast<HWND>(static_cast<uintptr_t>(number));
  return true;
}

bool GetMonitorBounds(HMONITOR monitor, RECT* bounds) {
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  if (!GetMonitorInfoW(monitor, &info)) return false;
  *bounds = info.rcMonitor;
  return true;
}

// Windows reports this for the foreground window only.
bool IsExclusiveFullscreen() {
  QUERY_USER_NOTIFICATION_STATE state{};
  return SUCCEEDED(SHQueryUserNotificationState(&state)) &&
         state == QUNS_RUNNING_D3D_FULL_SCREEN;
}
}  // namespace

OverlayHandler::~OverlayHandler() { CloseWindow(); }

LRESULT CALLBACK OverlayHandler::WindowProc(HWND window, UINT message,
                                             WPARAM wparam, LPARAM lparam) {
  auto* self = reinterpret_cast<OverlayHandler*>(GetWindowLongPtrW(window, GWLP_USERDATA));
  if (message == WM_NCCREATE) {
    const auto* create = reinterpret_cast<CREATESTRUCTW*>(lparam);
    self = static_cast<OverlayHandler*>(create->lpCreateParams);
    SetWindowLongPtrW(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
  }
  if (message == WM_MOUSEACTIVATE) return MA_NOACTIVATE;
  if (message == WM_NCHITTEST) return HTTRANSPARENT;
  // Only overlay.close/stop/detach own the window lifetime; ignore external closes.
  if (message == WM_CLOSE) return 0;
  if (message == WM_NCDESTROY) {
    SetWindowLongPtrW(window, GWLP_USERDATA, 0);
    // Destroyed outside CloseWindow(): drop the stale handle so create/start rebuild it.
    if (self && self->window_ == window) {
      self->window_ = nullptr;
      self->tracking_ = false;
      self->translucent_ = false;
      self->visible_ = false;
      self->requested_visible_ = false;
      self->state_ = self->HasTarget() ? "attached" : "idle";
    }
    return DefWindowProcW(window, message, wparam, lparam);
  }
  if (self && message == WM_TIMER && wparam == kTrackingTimer) {
    self->UpdateTarget();
    return 0;
  }
  if (self && message == WM_PAINT) {
    self->Paint(window);
    return 0;
  }
  return DefWindowProcW(window, message, wparam, lparam);
}

void OverlayHandler::Paint(HWND window) {
  PAINTSTRUCT paint{};
  HDC dc = BeginPaint(window, &paint);
  if (translucent_) {
    EndPaint(window, &paint);
    return;
  }
  RECT area{};
  GetClientRect(window, &area);
  if (renderer_.has_frame()) {
    const int width = area.right - area.left, height = area.bottom - area.top;
    HDC buffer = width > 0 && height > 0 ? CreateCompatibleDC(dc) : nullptr;
    HBITMAP bitmap = buffer ? CreateCompatibleBitmap(dc, width, height) : nullptr;
    HGDIOBJ previous = bitmap ? SelectObject(buffer, bitmap) : nullptr;
    HDC output = previous ? buffer : dc;
    HBRUSH key = CreateSolidBrush(kTransparent);
    if (key) {
      FillRect(output, &area, key);
      DeleteObject(key);
    }
    renderer_.Paint(output, area);
    if (previous) {
      BitBlt(dc, 0, 0, width, height, buffer, 0, 0, SRCCOPY);
      SelectObject(buffer, previous);
    }
    if (bitmap) DeleteObject(bitmap);
    if (buffer) DeleteDC(buffer);
    EndPaint(window, &paint);
    return;
  }
  HBRUSH background = CreateSolidBrush(kTransparent);
  if (background) {
    FillRect(dc, &area, background);
    DeleteObject(background);
  }
  const int scale = static_cast<int>(dpi_);
  HFONT font = CreateFontW(-MulDiv(32, scale, 96), 0, 0, 0, FW_NORMAL,
      FALSE, FALSE, FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
      CLIP_DEFAULT_PRECIS, NONANTIALIASED_QUALITY, DEFAULT_PITCH, L"Malgun Gothic");
  HGDIOBJ previous = font ? SelectObject(dc, font) : nullptr;
  SetBkMode(dc, TRANSPARENT);
  SetTextColor(dc, RGB(255, 255, 255));
  const wchar_t* labels[] = {L"\uc548\ub155\ud558\uc138\uc694", L"\uac8c\uc784 \uc2dc\uc791", L"\uc124\uc815", L"\uc885\ub8cc"};
  int y = MulDiv(16, scale, 96);
  for (const auto* label : labels) {
    RECT box{MulDiv(16, scale, 96), y, area.right, y + MulDiv(48, scale, 96)};
    DrawTextW(dc, label, -1, &box, DT_LEFT | DT_SINGLELINE | DT_NOPREFIX);
    y += MulDiv(56, scale, 96);
  }
  if (font) {
    SelectObject(dc, previous);
    DeleteObject(font);
  }
  EndPaint(window, &paint);
}

void OverlayHandler::Redraw() {
  if (!window_) return;
  const bool translucent = renderer_.has_frame() && renderer_.translucent() &&
      !translucent_failed_;
  if (translucent) {
    if (SetTranslucent(true) && PresentTranslucent()) return;
    // An opaque background is better than no translation.
    translucent_failed_ = true;
  }
  SetTranslucent(false);
  InvalidateRect(window_, nullptr, FALSE);
}

bool OverlayHandler::SetTranslucent(bool translucent) {
  if (translucent_ == translucent) return true;
  // Windows changes the kind of a layered window only after the style is
  // cleared. Hidden meanwhile, because it would cover the target and its input.
  if (visible_) ShowWindow(window_, SW_HIDE);
  const LONG_PTR style = GetWindowLongPtrW(window_, GWL_EXSTYLE);
  SetWindowLongPtrW(window_, GWL_EXSTYLE, style & ~WS_EX_LAYERED);
  SetWindowLongPtrW(window_, GWL_EXSTYLE, style | WS_EX_LAYERED);
  translucent_ = translucent;
  const bool ready = translucent ||
      SetLayeredWindowAttributes(window_, kTransparent, 255, LWA_COLORKEY) != 0;
  if (visible_) ShowWindow(window_, SW_SHOWNOACTIVATE);
  return ready;
}

bool OverlayHandler::PresentTranslucent() {
  RECT area{};
  if (!GetClientRect(window_, &area)) return false;
  SIZE size{area.right, area.bottom};
  if (size.cx <= 0 || size.cy <= 0) return true;
  BITMAPINFO info{};
  info.bmiHeader.biSize = sizeof(info.bmiHeader);
  info.bmiHeader.biWidth = size.cx;
  info.bmiHeader.biHeight = -size.cy;  // Top-down.
  info.bmiHeader.biPlanes = 1;
  info.bmiHeader.biBitCount = 32;
  info.bmiHeader.biCompression = BI_RGB;
  HDC buffer = CreateCompatibleDC(nullptr);
  void* pixels = nullptr;
  HBITMAP bitmap = buffer ? CreateDIBSection(buffer, &info, DIB_RGB_COLORS,
      &pixels, nullptr, 0) : nullptr;
  HGDIOBJ previous = bitmap ? SelectObject(buffer, bitmap) : nullptr;
  bool shown = false;
  if (previous) {
    renderer_.PaintTranslucent(buffer, static_cast<uint32_t*>(pixels), size.cx,
        size.cy);
    POINT source{};
    BLENDFUNCTION blend{AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
    shown = UpdateLayeredWindow(window_, nullptr, nullptr, &size, buffer,
        &source, 0, &blend, ULW_ALPHA) != 0;
    SelectObject(buffer, previous);
  }
  if (bitmap) DeleteObject(bitmap);
  if (buffer) DeleteDC(buffer);
  return shown;
}

bool OverlayHandler::CreateWindowIfNeeded() {
  if (window_) return true;
  WNDCLASSW wc{};
  wc.lpfnWndProc = WindowProc;
  wc.hInstance = GetModuleHandleW(nullptr);
  wc.lpszClassName = kClassName;
  if (!RegisterClassW(&wc) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) return false;
  window_ = CreateWindowExW(WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_TOPMOST |
      WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW, kClassName, L"Albino Overlay PoC",
      WS_POPUP, 100, 100, 480, 256, nullptr, nullptr, wc.hInstance, this);
  if (!window_) return false;
  if (!SetLayeredWindowAttributes(window_, kTransparent, 255, LWA_COLORKEY)) {
    DestroyWindow(window_);
    window_ = nullptr;
    return false;
  }
  return true;
}

void OverlayHandler::StopTracking() {
  if (window_) KillTimer(window_, kTrackingTimer);
  tracking_ = false;
  exclusive_fullscreen_ = false;
}

void OverlayHandler::CloseWindow() {
  StopTracking();
  if (window_) DestroyWindow(window_);
  window_ = nullptr;
  translucent_ = false;
  visible_ = false;
  requested_visible_ = false;
}

bool OverlayHandler::Attach(HWND target) {
  DWORD pid = 0;
  const DWORD tid = GetWindowThreadProcessId(target, &pid);
  RECT bounds{};
  POINT origin{};
  if (!IsWindow(target) || !GetClientRect(target, &bounds) || !tid ||
      !ClientToScreen(target, &origin) ||
      pid == GetCurrentProcessId() || GetAncestor(target, GA_ROOT) != target) return false;
  StopTracking();
  target_ = target;
  monitor_ = nullptr;
  target_pid_ = pid;
  target_tid_ = tid;
  OffsetRect(&bounds, origin.x, origin.y);
  bounds_ = bounds;
  dpi_ = GetDpiForWindow(target);
  if (!dpi_) dpi_ = 96;
  state_ = "attached";
  return true;
}

bool OverlayHandler::AttachMonitor(HMONITOR monitor) {
  RECT bounds{};
  if (!GetMonitorBounds(monitor, &bounds)) return false;
  StopTracking();
  target_ = nullptr;
  monitor_ = monitor;
  bounds_ = bounds;
  // Replaced by the DPI of the overlay once it is on the monitor.
  dpi_ = 96;
  state_ = "attached";
  return true;
}

void OverlayHandler::TargetClosed() {
  CloseWindow();
  target_ = nullptr;
  monitor_ = nullptr;
  state_ = "target_closed";
}

void OverlayHandler::UpdateTarget() {
  if (!tracking_ || !window_) return;
  const HWND foreground = GetForegroundWindow();
  DWORD pid = 0;
  bool active = false;
  RECT next{};
  if (monitor_) {
    if (!GetMonitorBounds(monitor_, &next)) {
      TargetClosed();
      return;
    }
    // Every program on the monitor is translated, but the overlay must not
    // cover this app while the user works in it.
    GetWindowThreadProcessId(foreground, &pid);
    const bool on_monitor = foreground &&
        MonitorFromWindow(foreground, MONITOR_DEFAULTTONULL) == monitor_;
    active = !on_monitor || pid != GetCurrentProcessId();
    exclusive_fullscreen_ = on_monitor && IsExclusiveFullscreen();
  } else {
    const DWORD tid = GetWindowThreadProcessId(target_, &pid);
    if (!IsWindow(target_) || pid != target_pid_ || tid != target_tid_) {
      TargetClosed();
      return;
    }
    active = foreground && GetAncestor(foreground, GA_ROOTOWNER) ==
        GetAncestor(target_, GA_ROOTOWNER);
    // Leaving an exclusive full screen usually minimizes the target, so the last
    // answer is kept until the target is in front again.
    if (active && !IsIconic(target_)) {
      exclusive_fullscreen_ = IsExclusiveFullscreen();
    }
    RECT client{};
    POINT origin{};
    if (IsIconic(target_) || !IsWindowVisible(target_) ||
        !GetClientRect(target_, &client) || !ClientToScreen(target_, &origin) ||
        client.right <= 0 || client.bottom <= 0) {
      if (visible_) ShowWindow(window_, SW_HIDE);
      visible_ = false;
      state_ = requested_visible_ ? "suspended" : "hidden";
      return;
    }
    next = {origin.x, origin.y, origin.x + client.right, origin.y + client.bottom};
  }
  // PerMonitorV2 makes these screen coordinates physical pixels. Do not scale again.
  const UINT next_dpi = GetDpiForWindow(window_);
  const bool changed = !EqualRect(&bounds_, &next) || (next_dpi && dpi_ != next_dpi);
  bounds_ = next;
  if (changed) {
    if (!SetWindowPos(window_, nullptr, next.left, next.top,
        next.right - next.left, next.bottom - next.top,
        SWP_NOZORDER | SWP_NOACTIVATE)) {
      ShowWindow(window_, SW_HIDE);
      visible_ = false;
      state_ = "position_error";
      return;
    }
    const UINT monitor_dpi = GetDpiForWindow(window_);
    if (monitor_dpi) dpi_ = monitor_dpi;
    Redraw();
  }
  if (!active) {
    if (visible_) ShowWindow(window_, SW_HIDE);
    visible_ = false;
    state_ = requested_visible_ ? "suspended" : "hidden";
    return;
  }
  if (requested_visible_ && (changed || !visible_)) {
    if (SetWindowPos(window_, HWND_TOPMOST, next.left, next.top,
        next.right - next.left, next.bottom - next.top,
        SWP_NOACTIVATE | SWP_SHOWWINDOW)) {
      visible_ = true;
      // Query the per-monitor aware overlay after moving it to the target monitor.
      const UINT monitor_dpi = GetDpiForWindow(window_);
      if (monitor_dpi) dpi_ = monitor_dpi;
      Redraw();
    } else {
      ShowWindow(window_, SW_HIDE);
      visible_ = false;
      state_ = "position_error";
      return;
    }
  } else if (!requested_visible_ && visible_) {
    ShowWindow(window_, SW_HIDE);
    visible_ = false;
  }
  state_ = visible_ ? "visible" : "hidden";
}

flutter::EncodableValue OverlayHandler::Status() const {
  using Value = flutter::EncodableValue;
  using Map = flutter::EncodableMap;
  return Value(Map{{Value("state"), Value(std::string(state_))},
      {Value("tracking"), Value(tracking_)}, {Value("visible"), Value(visible_)},
      {Value("minimized"), Value(target_ != nullptr && IsIconic(target_) != FALSE)},
      {Value("exclusiveFullscreen"), Value(exclusive_fullscreen_)},
      {Value("x"), Value(static_cast<int32_t>(bounds_.left))},
      {Value("y"), Value(static_cast<int32_t>(bounds_.top))},
      {Value("width"), Value(static_cast<int32_t>(bounds_.right - bounds_.left))},
      {Value("height"), Value(static_cast<int32_t>(bounds_.bottom - bounds_.top))},
      {Value("dpi"), Value(static_cast<int32_t>(dpi_))}});
}

void OverlayHandler::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    flutter::MethodResult<flutter::EncodableValue>* result) {
  const auto& method = call.method_name();
  if (method == "overlay.setFrame") {
    const auto update = renderer_.SetFrame(call.arguments());
    if (update == OverlayRenderer::Update::kInvalid) {
      result->Error("invalid_frame", "Invalid translation frame.");
      return;
    }
    if (update == OverlayRenderer::Update::kAccepted) Redraw();
    result->Success(flutter::EncodableValue(update == OverlayRenderer::Update::kAccepted));
    return;
  }
  if (method == "overlay.clearFrame") {
    renderer_.Clear();
    Redraw();
    result->Success();
    return;
  }
  if (method == "overlay.setStyle") {
    if (!renderer_.SetStyle(call.arguments())) {
      result->Error("invalid_style", "Expected a text scale and contrast flag.");
      return;
    }
    Redraw();
    result->Success();
    return;
  }
  if (method == "overlay.setColors") {
    if (!renderer_.SetColors(call.arguments())) {
      result->Error("invalid_style", "Expected two colors and an opacity.");
      return;
    }
    translucent_failed_ = false;
    Redraw();
    if (translucent_failed_) {
      result->Error("overlay_style_failed", "Cannot show a translucent background.");
      return;
    }
    result->Success();
    return;
  }
  if (method == "overlay.setOffset") {
    if (!renderer_.SetOffset(call.arguments())) {
      result->Error("invalid_offset", "Expected offsets from -0.5 to 0.5.");
      return;
    }
    Redraw();
    result->Success();
    return;
  }
  if (method == "overlay.getStyle") {
    result->Success(renderer_.Style());
    return;
  }
  if (method == "overlay.getStatus") {
    result->Success(Status());
    return;
  }
  if (method == "overlay.attachMonitor") {
    // An HMONITOR as an integer, which arrives as int32 when it is small.
    const auto* value = call.arguments();
    const auto* int32 = value ? std::get_if<int32_t>(value) : nullptr;
    const auto* int64 = value ? std::get_if<int64_t>(value) : nullptr;
    const int64_t handle = int32 ? *int32 : int64 ? *int64 : 0;
    if (!AttachMonitor(reinterpret_cast<HMONITOR>(static_cast<intptr_t>(handle)))) {
      result->Error("invalid_target", "Target must be a connected monitor.");
      return;
    }
    requested_visible_ = false;
    if (window_) ShowWindow(window_, SW_HIDE);
    visible_ = false;
  } else if (method == "overlay.attach" || method == "overlay.attachForeground") {
    HWND target = GetForegroundWindow();
    if (method == "overlay.attach" && !ParseWindow(call.arguments(), &target)) {
      result->Error("invalid_target", "Expected a window handle string.");
      return;
    }
    if (!Attach(target)) {
      result->Error("invalid_target", "Target must be a valid external top-level window.");
      return;
    }
    requested_visible_ = false;
    if (window_) ShowWindow(window_, SW_HIDE);
    visible_ = false;
  } else if (method == "overlay.detach") {
    CloseWindow();
    target_ = nullptr;
    monitor_ = nullptr;
    state_ = "idle";
  } else if (method == "overlay.start") {
    DWORD pid = 0;
    if (!monitor_ && (!target_ ||
        GetWindowThreadProcessId(target_, &pid) != target_tid_ || pid != target_pid_)) {
      result->Error("invalid_target", "Attach a valid target first.");
      return;
    }
    if (!CreateWindowIfNeeded() || !SetTimer(window_, kTrackingTimer, kTrackingIntervalMs, nullptr)) {
      CloseWindow();
      result->Error("tracking_start_failed", "Cannot start overlay tracking.");
      return;
    }
    // Capture excludes visible windows before each read. Done here as well, so
    // that a frame taken right after the overlay appears does not contain it.
    if (monitor_) SetWindowDisplayAffinity(window_, WDA_EXCLUDEFROMCAPTURE);
    tracking_ = true;
    requested_visible_ = true;
    UpdateTarget();
  } else if (method == "overlay.stop") {
    CloseWindow();
    state_ = HasTarget() ? "attached" : "idle";
  } else if (method == "overlay.create") {
    if (!CreateWindowIfNeeded()) {
      result->Error("overlay_create_failed", "Cannot create overlay window.");
      return;
    }
  } else if (method == "overlay.close") {
    CloseWindow();
    state_ = HasTarget() ? "attached" : "idle";
  } else if (method == "overlay.show" || method == "overlay.hide") {
    if (!window_) {
      result->Error("overlay_not_created", "Create the overlay first.");
      return;
    }
    requested_visible_ = method == "overlay.show";
    if (tracking_) UpdateTarget();
    else if (requested_visible_) {
      if (!SetWindowPos(window_, HWND_TOPMOST, 0, 0, 0, 0,
          SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW)) {
        result->Error("overlay_show_failed", "Cannot show overlay window.");
        return;
      }
      visible_ = true;
      state_ = "visible";
    } else {
      ShowWindow(window_, SW_HIDE);
      visible_ = false;
      state_ = "hidden";
    }
  } else {
    result->NotImplemented();
    return;
  }
  result->Success();
}
