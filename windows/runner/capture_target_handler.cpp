#include "capture_target_handler.h"

#include <Windows.h>
#include <dwmapi.h>
#include <shellscalingapi.h>

#include <cstdint>
#include <string>
#include <vector>

#include "utils.h"

namespace capture_target_handler {
namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

EncodableValue MakeTarget(const char* kind, const void* handle,
                          const std::string& title, const RECT& bounds,
                          UINT dpi, bool is_primary) {
  EncodableMap target;
  target[EncodableValue("kind")] = EncodableValue(kind);
  target[EncodableValue("handle")] = EncodableValue(
      static_cast<std::int64_t>(reinterpret_cast<std::intptr_t>(handle)));
  target[EncodableValue("title")] = EncodableValue(title);
  target[EncodableValue("x")] =
      EncodableValue(static_cast<std::int32_t>(bounds.left));
  target[EncodableValue("y")] =
      EncodableValue(static_cast<std::int32_t>(bounds.top));
  target[EncodableValue("width")] =
      EncodableValue(static_cast<std::int32_t>(bounds.right - bounds.left));
  target[EncodableValue("height")] =
      EncodableValue(static_cast<std::int32_t>(bounds.bottom - bounds.top));
  target[EncodableValue("dpi")] =
      EncodableValue(static_cast<std::int32_t>(dpi));
  target[EncodableValue("isPrimary")] = EncodableValue(is_primary);
  return EncodableValue(target);
}

bool HasArea(const RECT& rect) {
  return rect.right > rect.left && rect.bottom > rect.top;
}

bool IsCapturableWindow(HWND window) {
  if (!IsWindowVisible(window) || IsIconic(window) ||
      window == GetShellWindow() || GetAncestor(window, GA_ROOT) != window) {
    return false;
  }

  if ((GetWindowLongPtrW(window, GWL_EXSTYLE) & WS_EX_TOOLWINDOW) != 0) {
    return false;
  }

  // The app must not offer its own windows, or translations would be read back.
  DWORD process_id = 0;
  GetWindowThreadProcessId(window, &process_id);
  if (process_id == GetCurrentProcessId()) {
    return false;
  }

  // Suspended store apps and windows on other virtual desktops stay "visible"
  // but are cloaked by DWM.
  DWORD cloaked = 0;
  return FAILED(DwmGetWindowAttribute(window, DWMWA_CLOAKED, &cloaked,
                                      sizeof(cloaked))) ||
         cloaked == 0;
}

BOOL CALLBACK CollectWindow(HWND window, LPARAM parameter) {
  // Exceptions must not unwind through the Win32 enumeration.
  try {
    if (!IsCapturableWindow(window)) {
      return TRUE;
    }

    const int length = GetWindowTextLengthW(window);
    if (length <= 0) {
      return TRUE;
    }
    std::vector<wchar_t> title(static_cast<size_t>(length) + 1);
    GetWindowTextW(window, title.data(), length + 1);

    // GetWindowRect includes the invisible resize border, which is not part of
    // the captured image.
    RECT bounds{};
    if (FAILED(DwmGetWindowAttribute(window, DWMWA_EXTENDED_FRAME_BOUNDS,
                                     &bounds, sizeof(bounds))) &&
        !GetWindowRect(window, &bounds)) {
      return TRUE;
    }
    if (!HasArea(bounds)) {
      return TRUE;
    }

    reinterpret_cast<EncodableList*>(parameter)->push_back(
        MakeTarget("window", window, Utf8FromUtf16(title.data()), bounds,
                   GetDpiForWindow(window), false));
    return TRUE;
  } catch (...) {
    return FALSE;
  }
}

BOOL CALLBACK CollectMonitor(HMONITOR monitor, HDC, LPRECT,
                             LPARAM parameter) {
  try {
    MONITORINFOEXW info{};
    info.cbSize = sizeof(info);
    if (!GetMonitorInfoW(monitor, &info)) {
      return TRUE;
    }

    UINT dpi_x = USER_DEFAULT_SCREEN_DPI;
    UINT dpi_y = USER_DEFAULT_SCREEN_DPI;
    GetDpiForMonitor(monitor, MDT_EFFECTIVE_DPI, &dpi_x, &dpi_y);

    reinterpret_cast<EncodableList*>(parameter)->push_back(MakeTarget(
        "monitor", monitor, Utf8FromUtf16(info.szDevice), info.rcMonitor,
        dpi_x, (info.dwFlags & MONITORINFOF_PRIMARY) != 0));
    return TRUE;
  } catch (...) {
    return FALSE;
  }
}

void ListTargets(flutter::MethodResult<EncodableValue>* result) {
  EncodableList targets;
  const auto parameter = reinterpret_cast<LPARAM>(&targets);
  if (!EnumDisplayMonitors(nullptr, nullptr, CollectMonitor, parameter) ||
      !EnumWindows(CollectWindow, parameter)) {
    result->Error("capture_list_failed", "Cannot list capture targets.");
    return;
  }
  result->Success(EncodableValue(targets));
}

}  // namespace

void HandleMethodCall(
    const flutter::MethodCall<EncodableValue>& method_call,
    flutter::MethodResult<EncodableValue>* result) {
  if (method_call.method_name() == kListTargetsMethod) {
    ListTargets(result);
    return;
  }

  result->NotImplemented();
}

}  // namespace capture_target_handler
