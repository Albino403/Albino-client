#include "caption_handler.h"

#include <winrt/base.h>

#include <algorithm>
#include <cstdint>
#include <utility>
#include <variant>

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;

constexpr wchar_t kClassName[] = L"AlbinoCaption";
constexpr UINT_PTR kFollowTimer = 1;
constexpr UINT kFollowIntervalMs = 250;
constexpr size_t kMaxTextLength = 1000;
constexpr BYTE kOpacity = 217;  // 85%.
constexpr UINT kTextFormat = DT_CENTER | DT_WORDBREAK | DT_NOPREFIX;

const EncodableValue* Find(const EncodableValue* arguments, const char* key) {
  const auto* map = arguments ? std::get_if<EncodableMap>(arguments) : nullptr;
  if (!map) return nullptr;
  const auto item = map->find(EncodableValue(std::string(key)));
  return item == map->end() ? nullptr : &item->second;
}

std::wstring ReadText(const EncodableValue* value) {
  const auto* text = value ? std::get_if<std::string>(value) : nullptr;
  if (!text) return {};
  std::wstring result(winrt::to_hstring(*text));
  if (result.size() > kMaxTextLength) result.resize(kMaxTextLength);
  return result;
}

HWND ReadWindow(const EncodableValue* value) {
  int64_t handle = 0;
  if (value) {
    if (const auto* small_value = std::get_if<int32_t>(value)) handle = *small_value;
    if (const auto* large_value = std::get_if<int64_t>(value)) handle = *large_value;
  }
  return reinterpret_cast<HWND>(static_cast<intptr_t>(handle));
}

HFONT CreateCaptionFont(int size, int weight) {
  return CreateFontW(-size, 0, 0, 0, weight, FALSE, FALSE, FALSE,
      DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
      ANTIALIASED_QUALITY, DEFAULT_PITCH, L"Malgun Gothic");
}

HFONT TextFont(int size) { return CreateCaptionFont(size, FW_BOLD); }
HFONT OriginalFont(int size) {
  return CreateCaptionFont((std::max)(size * 7 / 10, 12), FW_NORMAL);
}

int PaddingFor(int font_size) { return font_size / 2; }

// Draws |text| at the top of |area| and returns its height. With DT_CALCRECT
// only measures it and stores the width that it needs in |width|.
int DrawLine(HDC dc, const std::wstring& text, HFONT font, const RECT& area,
             UINT flags, LONG* width) {
  if (text.empty() || !font) return 0;
  const HGDIOBJ previous = SelectObject(dc, font);
  RECT box = area;
  const int height = DrawTextW(dc, text.c_str(), -1, &box, kTextFormat | flags);
  if (width) *width = (std::max)(*width, box.right - box.left);
  SelectObject(dc, previous);
  return height;
}

}  // namespace

CaptionHandler::~CaptionHandler() { Hide(); }

LRESULT CALLBACK CaptionHandler::WindowProc(HWND window, UINT message,
                                            WPARAM wparam, LPARAM lparam) {
  auto* self = reinterpret_cast<CaptionHandler*>(
      GetWindowLongPtrW(window, GWLP_USERDATA));
  switch (message) {
    case WM_NCCREATE:
      SetWindowLongPtrW(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(
          reinterpret_cast<CREATESTRUCTW*>(lparam)->lpCreateParams));
      break;
    case WM_MOUSEACTIVATE:
      return MA_NOACTIVATE;
    case WM_NCHITTEST:
      return HTTRANSPARENT;
    case WM_CLOSE:
      return 0;
    case WM_DPICHANGED:
      // The size already follows the area under the caption.
      return 0;
    case WM_NCDESTROY:
      SetWindowLongPtrW(window, GWLP_USERDATA, 0);
      if (self && self->window_ == window) self->window_ = nullptr;
      break;
    case WM_TIMER:
      if (self && wparam == kFollowTimer) {
        self->Place(false);
        return 0;
      }
      break;
    case WM_PAINT:
      if (self) {
        self->Paint(window);
        return 0;
      }
      break;
  }
  return DefWindowProcW(window, message, wparam, lparam);
}

bool CaptionHandler::FindArea(RECT* area) {
  // A video keeps its caption while another program is used beside it.
  RECT client{};
  POINT origin{};
  if (target_ && IsWindow(target_) && IsWindowVisible(target_) &&
      !IsIconic(target_) && GetClientRect(target_, &client) &&
      ClientToScreen(target_, &origin) && client.right > 0 && client.bottom > 0) {
    *area = {origin.x, origin.y, origin.x + client.right, origin.y + client.bottom};
    return true;
  }
  const HWND foreground = GetForegroundWindow();
  DWORD process_id = 0;
  if (foreground) GetWindowThreadProcessId(foreground, &process_id);
  // Using this app must not move the caption away from the video.
  if (!monitor_ || (foreground && process_id != GetCurrentProcessId())) {
    monitor_ = MonitorFromWindow(foreground, MONITOR_DEFAULTTOPRIMARY);
  }
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  if (!GetMonitorInfoW(monitor_, &info)) {
    monitor_ = nullptr;  // Disconnected. Chosen again on the next call.
    return false;
  }
  *area = info.rcWork;
  return true;
}

bool CaptionHandler::Place(bool text_changed) {
  if (!window_) return false;
  RECT area{};
  if (!FindArea(&area)) return false;
  if (!text_changed && EqualRect(&area, &area_)) return true;
  const int width = area.right - area.left, height = area.bottom - area.top;
  const int font_size = std::clamp(height * 35 / 1000, 18, 80);
  const int padding = PaddingFor(font_size);
  const RECT limit{0, 0, (std::max)(1, width * 8 / 10 - 2 * padding), 0};

  HDC dc = GetDC(window_);
  if (!dc) return false;
  HFONT text_font = TextFont(font_size), original_font = OriginalFont(font_size);
  LONG text_width = 0;
  const int text_height =
      DrawLine(dc, original_, original_font, limit, DT_CALCRECT, &text_width) +
      DrawLine(dc, text_, text_font, limit, DT_CALCRECT, &text_width);
  if (text_font) DeleteObject(text_font);
  if (original_font) DeleteObject(original_font);
  ReleaseDC(window_, dc);
  if (text_width <= 0 || text_height <= 0) return false;

  const int box_width = text_width + 2 * padding;
  const int box_height = (std::min)(text_height + 2 * padding, height);
  const int left = area.left + (width - box_width) / 2;
  const int top = (std::max)(static_cast<int>(area.top),
      static_cast<int>(area.bottom) - height * 6 / 100 - box_height);
  if (!SetWindowPos(window_, HWND_TOPMOST, left, top, box_width, box_height,
      SWP_NOACTIVATE | SWP_SHOWWINDOW)) return false;
  area_ = area;
  font_size_ = font_size;
  InvalidateRect(window_, nullptr, FALSE);
  return true;
}

void CaptionHandler::Paint(HWND window) const {
  PAINTSTRUCT paint{};
  HDC dc = BeginPaint(window, &paint);
  RECT area{};
  GetClientRect(window, &area);
  FillRect(dc, &area, static_cast<HBRUSH>(GetStockObject(BLACK_BRUSH)));
  const int padding = PaddingFor(font_size_);
  InflateRect(&area, -padding, -padding);
  SetBkMode(dc, TRANSPARENT);
  HFONT text_font = TextFont(font_size_), original_font = OriginalFont(font_size_);
  SetTextColor(dc, RGB(210, 210, 210));
  area.top += DrawLine(dc, original_, original_font, area, 0, nullptr);
  SetTextColor(dc, RGB(255, 255, 255));
  DrawLine(dc, text_, text_font, area, 0, nullptr);
  if (text_font) DeleteObject(text_font);
  if (original_font) DeleteObject(original_font);
  EndPaint(window, &paint);
}

bool CaptionHandler::Show() {
  if (!window_) {
    WNDCLASSW window_class{};
    window_class.lpfnWndProc = WindowProc;
    window_class.hInstance = GetModuleHandleW(nullptr);
    window_class.lpszClassName = kClassName;
    if (!RegisterClassW(&window_class) &&
        GetLastError() != ERROR_CLASS_ALREADY_EXISTS) return false;
    window_ = CreateWindowExW(WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_TOPMOST |
        WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW, kClassName, L"Albino Caption",
        WS_POPUP, 0, 0, 1, 1, nullptr, nullptr, window_class.hInstance, this);
    if (!window_) return false;
    if (!SetLayeredWindowAttributes(window_, 0, kOpacity, LWA_ALPHA) ||
        !SetTimer(window_, kFollowTimer, kFollowIntervalMs, nullptr)) {
      return false;
    }
  }
  return Place(true);
}

void CaptionHandler::Hide() {
  // Destroying the window also ends its timer.
  if (window_) DestroyWindow(window_);
  window_ = nullptr;
}

void CaptionHandler::HandleMethodCall(
    const flutter::MethodCall<EncodableValue>& call,
    flutter::MethodResult<EncodableValue>* result) {
  const auto& method = call.method_name();
  if (method == "caption.show") {
    std::wstring text = ReadText(Find(call.arguments(), "text"));
    if (text.empty()) {
      result->Error("invalid_caption", "Expected a caption text.");
      return;
    }
    text_ = std::move(text);
    original_ = ReadText(Find(call.arguments(), "original"));
    target_ = ReadWindow(Find(call.arguments(), "targetHandle"));
    if (!Show()) {
      Hide();
      result->Error("caption_failed", "Cannot show the caption.");
      return;
    }
    result->Success();
  } else if (method == "caption.hide") {
    Hide();
    result->Success();
  } else {
    result->NotImplemented();
  }
}
