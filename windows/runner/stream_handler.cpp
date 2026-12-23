#include "stream_handler.h"

#include <Windows.h>

#include <algorithm>
#include <cstdint>
#include <optional>
#include <string>
#include <utility>

#include "capture_session.h"
#include "capture_session_handler.h"
#include "stream_session.h"

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

constexpr char kInfoMethod[] = "stream.info";
constexpr char kStartMethod[] = "stream.start";
constexpr char kStatusMethod[] = "stream.status";
constexpr char kSetCaptionsMethod[] = "stream.setCaptions";
constexpr char kPreviewMethod[] = "stream.readPreview";
constexpr char kStopMethod[] = "stream.stop";

constexpr std::size_t kMaxCaptions = 256;
constexpr std::size_t kMaxTextLength = 2000;

template <typename T>
const T* Find(const EncodableMap& map, const char* key) {
  const auto entry = map.find(EncodableValue(key));
  return entry == map.end() ? nullptr : std::get_if<T>(&entry->second);
}

std::optional<std::int64_t> FindInt(const EncodableMap& map, const char* key) {
  if (const auto* narrow = Find<std::int32_t>(map, key)) {
    return *narrow;
  }
  if (const auto* wide = Find<std::int64_t>(map, key)) {
    return *wide;
  }
  return std::nullopt;
}

std::optional<float> FindFloat(const EncodableMap& map, const char* key) {
  if (const auto* value = Find<double>(map, key)) {
    return static_cast<float>(*value);
  }
  if (const auto value = FindInt(map, key)) {
    return static_cast<float>(*value);
  }
  return std::nullopt;
}

std::wstring Utf16FromUtf8(const std::string& text) {
  const int size = static_cast<int>(text.size());
  const int length =
      MultiByteToWideChar(CP_UTF8, 0, text.data(), size, nullptr, 0);
  std::wstring wide(static_cast<std::size_t>(length), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text.data(), size, wide.data(), length);
  return wide;
}

// The libraries are loaded on first use, and a missing one would end the app.
bool LibrariesAvailable() {
  static const bool available = [] {
    for (const auto* name : {L"avutil-60.dll", L"swscale-9.dll",
                             L"avcodec-62.dll", L"avformat-62.dll"}) {
      if (LoadLibraryExW(name, nullptr, LOAD_LIBRARY_SEARCH_DEFAULT_DIRS) ==
          nullptr) {
        return false;
      }
    }
    // FFmpeg prints addresses, which can contain the stream key.
    av_log_set_level(AV_LOG_QUIET);
    return true;
  }();
  return available;
}

bool IsStreamAddress(const std::string& address) {
  return address.size() < 1024 && (address.rfind("rtmp://", 0) == 0 ||
                                   address.rfind("rtmps://", 0) == 0);
}

bool InRange(const std::optional<std::int64_t>& value, std::int64_t low,
             std::int64_t high) {
  return value && *value >= low && *value <= high;
}

}  // namespace

StreamHandler::StreamHandler() = default;

StreamHandler::~StreamHandler() {
  Stop();
  if (closing_.joinable()) {
    closing_.join();
  }
}

void StreamHandler::HandleMethodCall(
    const flutter::MethodCall<EncodableValue>& method_call,
    flutter::MethodResult<EncodableValue>* result) {
  const auto& method = method_call.method_name();
  if (method == kStopMethod) {
    Stop();
    result->Success();
    return;
  }
  if (!LibrariesAvailable()) {
    result->Error("stream_unavailable", "The FFmpeg libraries are missing.");
    return;
  }
  if (method == kInfoMethod) {
    EncodableMap info;
    info[EncodableValue("ffmpegVersion")] =
        EncodableValue(std::string(av_version_info()));
    info[EncodableValue("ffmpegLicense")] =
        EncodableValue(std::string(avformat_license()));
    result->Success(EncodableValue(std::move(info)));
  } else if (method == kStartMethod) {
    Start(method_call.arguments(), result);
  } else if (method == kStatusMethod) {
    Status(result);
  } else if (method == kSetCaptionsMethod) {
    SetCaptions(method_call.arguments(), result);
  } else if (method == kPreviewMethod) {
    auto jpeg =
        session_ ? session_->TakePreview() : std::vector<std::uint8_t>();
    if (jpeg.empty()) {
      result->Success();
    } else {
      result->Success(EncodableValue(std::move(jpeg)));
    }
  } else {
    result->NotImplemented();
  }
}

void StreamHandler::Start(const EncodableValue* arguments,
                          flutter::MethodResult<EncodableValue>* result) {
  const auto* map =
      arguments == nullptr ? nullptr : std::get_if<EncodableMap>(arguments);
  const auto* kind = map ? Find<std::string>(*map, "kind") : nullptr;
  const auto* address = map ? Find<std::string>(*map, "address") : nullptr;
  const auto* key = map ? Find<std::string>(*map, "key") : nullptr;
  const auto* microphone = map ? Find<bool>(*map, "microphone") : nullptr;
  const auto handle = map ? FindInt(*map, "handle") : std::nullopt;
  const auto width = map ? FindInt(*map, "width") : std::nullopt;
  const auto height = map ? FindInt(*map, "height") : std::nullopt;
  const auto fps = map ? FindInt(*map, "fps") : std::nullopt;
  const auto bitrate = map ? FindInt(*map, "bitrateKbps") : std::nullopt;
  if (kind == nullptr || (*kind != "window" && *kind != "monitor") ||
      !handle || *handle == 0 || address == nullptr ||
      !IsStreamAddress(*address) || key == nullptr || key->empty() ||
      key->size() > 1024 || microphone == nullptr ||
      !InRange(width, 320, 1920) || !InRange(height, 180, 1080) ||
      *width % 2 != 0 || *height % 2 != 0 || !InRange(fps, 1, 60) ||
      !InRange(bitrate, 500, 20000)) {
    // Never repeats the arguments: they contain the stream key.
    result->Error("invalid_stream_arguments", "Invalid broadcast settings.");
    return;
  }

  Stop();
  if (closing_.joinable()) {
    // A platform can refuse a key that is still in use.
    closing_.join();
  }
  if (!CaptureSession::IsSupported()) {
    result->Error("capture_unsupported",
                  "Screen capture is not supported on this device.");
    return;
  }

  StreamSettings settings;
  const auto raw_handle = static_cast<std::intptr_t>(*handle);
  if (*kind == "window") {
    settings.window = reinterpret_cast<HWND>(raw_handle);
    if (!IsWindow(settings.window)) {
      result->Error("capture_target_closed", "The window no longer exists.");
      return;
    }
  } else {
    settings.monitor = reinterpret_cast<HMONITOR>(raw_handle);
    MONITORINFO info{};
    info.cbSize = sizeof(info);
    if (!GetMonitorInfoW(settings.monitor, &info)) {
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
  settings.format.width = static_cast<int>(*width);
  settings.format.height = static_cast<int>(*height);
  settings.format.fps = static_cast<int>(*fps);
  settings.format.bitrate_kbps = static_cast<int>(*bitrate);
  settings.microphone = *microphone;
  settings.address = *address;
  settings.key = *key;
  session_ = std::make_unique<StreamSession>(std::move(settings));
  result->Success();
}

void StreamHandler::Status(flutter::MethodResult<EncodableValue>* result) {
  if (!session_) {
    result->Error("stream_not_started", "Start a broadcast first.");
    return;
  }
  if (session_->captures_monitor()) {
    // Windows can appear at any time, and translation can show them again.
    SetOwnWindowsExcluded(true);
  }
  const auto status = session_->status();
  EncodableMap map;
  map[EncodableValue("state")] = EncodableValue(status.state);
  if (status.error != nullptr) {
    map[EncodableValue("error")] = EncodableValue(status.error);
  }
  map[EncodableValue("fps")] = EncodableValue(status.fps);
  map[EncodableValue("bitrateKbps")] = EncodableValue(status.bitrate_kbps);
  map[EncodableValue("droppedFrames")] = EncodableValue(status.dropped_frames);
  map[EncodableValue("reconnects")] = EncodableValue(status.reconnects);
  map[EncodableValue("sound")] = EncodableValue(status.sound);
  map[EncodableValue("microphone")] = EncodableValue(status.microphone);
  map[EncodableValue("minimized")] = EncodableValue(status.minimized);
  result->Success(EncodableValue(std::move(map)));
}

void StreamHandler::SetCaptions(
    const EncodableValue* arguments,
    flutter::MethodResult<EncodableValue>* result) {
  const auto* map =
      arguments == nullptr ? nullptr : std::get_if<EncodableMap>(arguments);
  const auto* items = map ? Find<EncodableList>(*map, "items") : nullptr;
  const auto width = map ? FindFloat(*map, "frameWidth") : std::nullopt;
  const auto height = map ? FindFloat(*map, "frameHeight") : std::nullopt;
  if (items == nullptr || !width || !height || !(*width > 0) ||
      !(*height > 0) || items->size() > kMaxCaptions) {
    result->Error("invalid_stream_captions", "Invalid captions.");
    return;
  }
  StreamCaptions captions;
  captions.frame_width = *width;
  captions.frame_height = *height;
  for (const auto& value : *items) {
    const auto* item = std::get_if<EncodableMap>(&value);
    const auto* text = item ? Find<std::string>(*item, "text") : nullptr;
    const auto x = item ? FindFloat(*item, "x") : std::nullopt;
    const auto y = item ? FindFloat(*item, "y") : std::nullopt;
    const auto w = item ? FindFloat(*item, "width") : std::nullopt;
    const auto h = item ? FindFloat(*item, "height") : std::nullopt;
    // Written so that NaN is rejected too.
    if (text == nullptr || text->size() > kMaxTextLength || !x || !y || !w ||
        !h || !(*x >= -100000 && *x <= 100000) ||
        !(*y >= -100000 && *y <= 100000) || !(*w > 0 && *w <= 100000) ||
        !(*h > 0 && *h <= 100000)) {
      result->Error("invalid_stream_captions", "Invalid captions.");
      return;
    }
    captions.items.push_back({Utf16FromUtf8(*text), *x, *y, *w, *h});
  }
  if (session_) {
    session_->SetCaptions(std::move(captions));
  }
  result->Success();
}

void StreamHandler::Stop() {
  if (!session_) {
    return;
  }
  const bool captured_monitor = session_->captures_monitor();
  if (closing_.joinable()) {
    closing_.join();
  }
  closing_ = std::thread(
      [session = std::move(session_)]() mutable { session.reset(); });
  if (captured_monitor) {
    SetOwnWindowsExcluded(false);
  }
}
