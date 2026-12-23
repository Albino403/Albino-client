#include "capture_session_handler.h"

#include <Windows.h>
#include <shellscalingapi.h>
#include <winrt/base.h>

#include <optional>
#include <string>
#include <utility>

#include "capture_session.h"

#ifndef WDA_EXCLUDEFROMCAPTURE
#define WDA_EXCLUDEFROMCAPTURE 0x00000011
#endif

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;

constexpr char kStartMethod[] = "capture.start";
constexpr char kReadFrameMethod[] = "capture.readFrame";
constexpr char kReadGrayMethod[] = "capture.readGray";
constexpr char kStopMethod[] = "capture.stop";

const EncodableValue* Find(const EncodableMap& map, const char* key) {
  const auto entry = map.find(EncodableValue(key));
  return entry == map.end() || entry->second.IsNull() ? nullptr
                                                      : &entry->second;
}

std::optional<std::int64_t> FindInt(const EncodableMap& map, const char* key) {
  const auto* value = Find(map, key);
  if (value == nullptr) {
    return std::nullopt;
  }
  if (const auto* narrow = std::get_if<std::int32_t>(value)) {
    return *narrow;
  }
  if (const auto* wide = std::get_if<std::int64_t>(value)) {
    return *wide;
  }
  return std::nullopt;
}

struct ReadRequest {
  std::int64_t after_frame_id = 0;
  std::optional<CaptureRegion> region;
};

// Returns nullopt when the region is invalid.
std::optional<ReadRequest> ParseReadRequest(const EncodableValue* arguments) {
  ReadRequest request;
  const auto* map =
      arguments == nullptr ? nullptr : std::get_if<EncodableMap>(arguments);
  if (map == nullptr) {
    return request;
  }
  request.after_frame_id = FindInt(*map, "afterFrameId").value_or(0);
  if (const auto* region_value = Find(*map, "region")) {
    const auto* region_map = std::get_if<EncodableMap>(region_value);
    const auto x = region_map ? FindInt(*region_map, "x") : std::nullopt;
    const auto y = region_map ? FindInt(*region_map, "y") : std::nullopt;
    const auto width =
        region_map ? FindInt(*region_map, "width") : std::nullopt;
    const auto height =
        region_map ? FindInt(*region_map, "height") : std::nullopt;
    if (!x || !y || !width || !height || *width <= 0 || *height <= 0) {
      return std::nullopt;
    }
    request.region = CaptureRegion{*x, *y, *width, *height};
  }
  return request;
}

struct AffinityRequest {
  DWORD affinity;
  bool succeeded;
};

BOOL CALLBACK ApplyAffinity(HWND window, LPARAM parameter) {
  DWORD process_id = 0;
  GetWindowThreadProcessId(window, &process_id);
  auto* request = reinterpret_cast<AffinityRequest*>(parameter);
  // A window that was hidden meanwhile must still be restored.
  if (process_id != GetCurrentProcessId() ||
      (request->affinity != WDA_NONE && !IsWindowVisible(window))) {
    return TRUE;
  }
  DWORD current = WDA_NONE;
  if (GetWindowDisplayAffinity(window, &current) &&
      current == request->affinity) {
    return TRUE;
  }
  if (!SetWindowDisplayAffinity(window, request->affinity)) {
    request->succeeded = false;
  }
  return TRUE;
}

// Hides this process's windows, including the overlay, from monitor capture so
// that translated text is not recognized again. Windows can appear at any time,
// so this runs before every read.
bool SetOwnWindowsExcluded(bool excluded) {
  AffinityRequest request{
      static_cast<DWORD>(excluded ? WDA_EXCLUDEFROMCAPTURE : WDA_NONE), true};
  EnumWindows(ApplyAffinity, reinterpret_cast<LPARAM>(&request));
  return request.succeeded;
}

// Fills the target's current position. Returns false when the target is gone.
bool AddTargetGeometry(const CaptureSession& session,
                       const CapturedImage& image, EncodableMap* frame) {
  RECT bounds{};
  UINT dpi = USER_DEFAULT_SCREEN_DPI;
  std::int64_t handle = 0;
  if (session.window() != nullptr) {
    handle = reinterpret_cast<std::intptr_t>(session.window());
    bounds = image.client_bounds;
    dpi = GetDpiForWindow(session.window());
  } else {
    handle = reinterpret_cast<std::intptr_t>(session.monitor());
    MONITORINFO info{};
    info.cbSize = sizeof(info);
    if (!GetMonitorInfoW(session.monitor(), &info)) {
      return false;
    }
    bounds = info.rcMonitor;
    UINT dpi_y = USER_DEFAULT_SCREEN_DPI;
    GetDpiForMonitor(session.monitor(), MDT_EFFECTIVE_DPI, &dpi, &dpi_y);
  }

  EncodableMap target;
  target[EncodableValue("x")] =
      EncodableValue(static_cast<std::int32_t>(bounds.left));
  target[EncodableValue("y")] =
      EncodableValue(static_cast<std::int32_t>(bounds.top));
  target[EncodableValue("width")] =
      EncodableValue(static_cast<std::int32_t>(bounds.right - bounds.left));
  target[EncodableValue("height")] =
      EncodableValue(static_cast<std::int32_t>(bounds.bottom - bounds.top));
  (*frame)[EncodableValue("targetBounds")] = EncodableValue(target);
  (*frame)[EncodableValue("targetHandle")] = EncodableValue(handle);
  (*frame)[EncodableValue("dpi")] =
      EncodableValue(static_cast<std::int32_t>(dpi));
  return true;
}

EncodableValue EncodeRegion(const CaptureRegion& region) {
  EncodableMap map;
  map[EncodableValue("x")] = EncodableValue(region.x);
  map[EncodableValue("y")] = EncodableValue(region.y);
  map[EncodableValue("width")] = EncodableValue(region.width);
  map[EncodableValue("height")] = EncodableValue(region.height);
  return EncodableValue(map);
}

EncodableMap EncodeGray(GrayImage gray) {
  EncodableMap map;
  map[EncodableValue("width")] = EncodableValue(gray.width);
  map[EncodableValue("height")] = EncodableValue(gray.height);
  map[EncodableValue("scale")] = EncodableValue(gray.scale);
  map[EncodableValue("pixels")] = EncodableValue(std::move(gray.pixels));
  return map;
}

}  // namespace

CaptureSessionHandler::CaptureSessionHandler() = default;

CaptureSessionHandler::~CaptureSessionHandler() { Stop(); }

void CaptureSessionHandler::HandleMethodCall(
    const flutter::MethodCall<EncodableValue>& method_call,
    flutter::MethodResult<EncodableValue>* result) {
  const auto& method = method_call.method_name();
  try {
    if (method == kStartMethod) {
      Start(method_call.arguments(), result);
    } else if (method == kReadFrameMethod) {
      ReadFrame(method_call.arguments(), result);
    } else if (method == kReadGrayMethod) {
      ReadGray(method_call.arguments(), result);
    } else if (method == kStopMethod) {
      Stop();
      result->Success();
    } else {
      result->NotImplemented();
    }
  } catch (const winrt::hresult_error& error) {
    Stop();
    result->Error("capture_failed", "Windows screen capture failed.",
                  EncodableValue(static_cast<std::int64_t>(error.code())));
  }
}

void CaptureSessionHandler::Start(
    const EncodableValue* arguments,
    flutter::MethodResult<EncodableValue>* result) {
  const auto* map =
      arguments == nullptr ? nullptr : std::get_if<EncodableMap>(arguments);
  const auto* kind_value = map == nullptr ? nullptr : Find(*map, "kind");
  const auto* kind = kind_value == nullptr
                         ? nullptr
                         : std::get_if<std::string>(kind_value);
  const auto handle =
      map == nullptr ? std::nullopt : FindInt(*map, "handle");
  if (kind == nullptr || !handle || *handle == 0 ||
      (*kind != "window" && *kind != "monitor")) {
    result->Error("invalid_arguments",
                  "capture.start needs a target kind and handle.");
    return;
  }

  Stop();
  if (!CaptureSession::IsSupported()) {
    result->Error("capture_unsupported",
                  "Screen capture is not supported on this device.");
    return;
  }

  const auto raw_handle = static_cast<std::intptr_t>(*handle);
  HWND window = nullptr;
  HMONITOR monitor = nullptr;
  if (*kind == "window") {
    window = reinterpret_cast<HWND>(raw_handle);
    if (!IsWindow(window)) {
      result->Error("capture_target_closed", "The window no longer exists.");
      return;
    }
  } else {
    monitor = reinterpret_cast<HMONITOR>(raw_handle);
    MONITORINFO info{};
    info.cbSize = sizeof(info);
    if (!GetMonitorInfoW(monitor, &info)) {
      result->Error("capture_target_closed", "The monitor no longer exists.");
      return;
    }
    if (!SetOwnWindowsExcluded(true)) {
      SetOwnWindowsExcluded(false);
      result->Error("capture_exclusion_failed",
                    "Cannot hide the app from monitor capture.");
      return;
    }
  }

  try {
    session_ =
        std::make_unique<CaptureSession>(window, monitor, last_frame_id_);
  } catch (...) {
    if (monitor != nullptr) {
      SetOwnWindowsExcluded(false);
    }
    throw;
  }
  if (session_->IsTargetProtected()) {
    Stop();
    result->Error("capture_target_protected",
                  "The window does not allow screen capture.");
    return;
  }
  result->Success();
}

void CaptureSessionHandler::ReadFrame(
    const EncodableValue* arguments,
    flutter::MethodResult<EncodableValue>* result) {
  const auto request = ParseReadRequest(arguments);
  if (!request) {
    result->Error("invalid_arguments", "The capture region is invalid.");
    return;
  }

  if (!session_) {
    result->Error("capture_not_started", "Start a capture session first.");
    return;
  }
  if (session_->IsTargetClosed()) {
    Stop();
    result->Error("capture_target_closed", "The capture target was closed.");
    return;
  }
  if (session_->IsTargetProtected()) {
    Stop();
    result->Error("capture_target_protected",
                  "The window does not allow screen capture.");
    return;
  }
  if (session_->monitor() != nullptr && !SetOwnWindowsExcluded(true)) {
    Stop();
    result->Error("capture_exclusion_failed",
                  "Cannot hide the app from monitor capture.");
    return;
  }

  auto image = session_->ReadFrame(request->after_frame_id, request->region);
  if (!image) {
    result->Success();
    return;
  }
  if (image->jpeg.empty()) {
    result->Error("capture_region_outside",
                  "The capture region is outside the captured frame.");
    return;
  }

  EncodableMap frame;
  if (!AddTargetGeometry(*session_, *image, &frame)) {
    Stop();
    result->Error("capture_target_closed", "The capture target was closed.");
    return;
  }
  frame[EncodableValue("frameId")] = EncodableValue(image->frame_id);
  frame[EncodableValue("frameWidth")] = EncodableValue(image->frame_width);
  frame[EncodableValue("frameHeight")] = EncodableValue(image->frame_height);
  frame[EncodableValue("region")] = EncodeRegion(image->region);
  frame[EncodableValue("black")] = EncodableValue(image->black);
  if (!image->gray.pixels.empty()) {
    frame[EncodableValue("gray")] =
        EncodableValue(EncodeGray(std::move(image->gray)));
  }
  frame[EncodableValue("imageBytes")] = EncodableValue(std::move(image->jpeg));
  result->Success(EncodableValue(std::move(frame)));
}

void CaptureSessionHandler::ReadGray(
    const EncodableValue* arguments,
    flutter::MethodResult<EncodableValue>* result) {
  const auto request = ParseReadRequest(arguments);
  if (!request) {
    result->Error("invalid_arguments", "The capture region is invalid.");
    return;
  }
  // Problems with the target only skip this image. ReadFrame reports them and
  // ends the session.
  if (!session_ || session_->IsTargetClosed() ||
      session_->IsTargetProtected() ||
      session_->last_frame_id() <= request->after_frame_id ||
      (session_->monitor() != nullptr && !SetOwnWindowsExcluded(true))) {
    result->Success();
    return;
  }
  std::optional<CapturedImage> image;
  try {
    image = session_->ReadFrame(request->after_frame_id, request->region,
                                /*encode_jpeg=*/false);
  } catch (const winrt::hresult_error&) {
    result->Success();
    return;
  }
  if (!image || image->gray.pixels.empty()) {
    result->Success();
    return;
  }
  EncodableMap frame = EncodeGray(std::move(image->gray));
  frame[EncodableValue("frameId")] = EncodableValue(image->frame_id);
  result->Success(EncodableValue(std::move(frame)));
}

void CaptureSessionHandler::Stop() {
  if (!session_) {
    return;
  }
  last_frame_id_ = session_->last_frame_id();
  const bool captured_monitor = session_->monitor() != nullptr;
  session_.reset();
  if (captured_monitor) {
    SetOwnWindowsExcluded(false);
  }
}
