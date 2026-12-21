#include "overlay_handler.h"

namespace {
constexpr wchar_t kClassName[] = L"AlbinoOverlayPoc";
constexpr COLORREF kTransparent = RGB(255, 0, 255);

LRESULT CALLBACK OverlayProc(HWND window, UINT message, WPARAM wparam,
                             LPARAM lparam) {
  if (message == WM_MOUSEACTIVATE) return MA_NOACTIVATE;
  if (message == WM_NCHITTEST) return HTTRANSPARENT;
  if (message == WM_PAINT) {
    PAINTSTRUCT paint{};
    HDC dc = BeginPaint(window, &paint);
    RECT area{};
    GetClientRect(window, &area);
    HBRUSH background = CreateSolidBrush(kTransparent);
    FillRect(dc, &area, background);
    DeleteObject(background);
    HFONT font = CreateFontW(-32, 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE,
                            DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
                            CLIP_DEFAULT_PRECIS, NONANTIALIASED_QUALITY,
                            DEFAULT_PITCH, L"Malgun Gothic");
    HGDIOBJ previous = font ? SelectObject(dc, font) : nullptr;
    SetBkMode(dc, TRANSPARENT);
    SetTextColor(dc, RGB(255, 255, 255));
    const wchar_t* labels[] = {L"\uc548\ub155\ud558\uc138\uc694", L"\uac8c\uc784 \uc2dc\uc791", L"\uc124\uc815", L"\uc885\ub8cc"};
    int y = 16;
    for (const auto* label : labels) {
      RECT box{16, y, 450, y + 48};
      DrawTextW(dc, label, -1, &box, DT_LEFT | DT_SINGLELINE | DT_NOPREFIX);
      y += 56;
    }
    if (font) {
      SelectObject(dc, previous);
      DeleteObject(font);
    }
    EndPaint(window, &paint);
    return 0;
  }
  return DefWindowProcW(window, message, wparam, lparam);
}
}

OverlayHandler::~OverlayHandler() {
  if (window_) DestroyWindow(window_);
}

void OverlayHandler::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    flutter::MethodResult<flutter::EncodableValue>* result) {
  const auto& method = call.method_name();
  if (method == "overlay.create") {
    if (!window_) {
      WNDCLASSW wc{};
      wc.lpfnWndProc = OverlayProc;
      wc.hInstance = GetModuleHandleW(nullptr);
      wc.lpszClassName = kClassName;
      if (!RegisterClassW(&wc) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) {
        result->Error("overlay_create_failed", "Cannot register overlay class.");
        return;
      }
      window_ = CreateWindowExW(
          WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_TOPMOST |
              WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW,
          kClassName, L"Albino Overlay PoC", WS_POPUP,
          100, 100, 480, 256, nullptr, nullptr, wc.hInstance, nullptr);
      if (!window_) {
        result->Error("overlay_create_failed", "Cannot create overlay window.");
        return;
      }
      if (!SetLayeredWindowAttributes(window_, kTransparent, 255, LWA_COLORKEY)) {
        DestroyWindow(window_);
        window_ = nullptr;
        result->Error("overlay_create_failed", "Cannot configure transparency.");
        return;
      }
    }
  } else if (method == "overlay.close") {
    if (window_ && !DestroyWindow(window_)) {
      result->Error("overlay_close_failed", "Cannot close overlay window.");
      return;
    }
    window_ = nullptr;
  } else if (method == "overlay.show" || method == "overlay.hide") {
    if (!window_) {
      result->Error("overlay_not_created", "Create the overlay first.");
      return;
    }
    if (method == "overlay.show") {
      if (!SetWindowPos(window_, HWND_TOPMOST, 0, 0, 0, 0,
                        SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW)) {
        result->Error("overlay_show_failed", "Cannot show overlay window.");
        return;
      }
    } else {
      ShowWindow(window_, SW_HIDE);
    }
  } else {
    result->NotImplemented();
    return;
  }
  result->Success();
}
