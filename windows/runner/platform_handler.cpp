#include "platform_handler.h"

#include <Windows.h>

#include <cstdint>
#include <string>

namespace platform_handler {
namespace {

constexpr char kGetInfoMethod[] = "platform.getInfo";

void GetPlatformInfo(
    const flutter::MethodCall<flutter::EncodableValue>& method_call,
    flutter::MethodResult<flutter::EncodableValue>* result) {
  if (method_call.arguments() != nullptr) {
    result->Error("invalid_arguments",
                  "platform.getInfo does not accept arguments.");
    return;
  }

  flutter::EncodableMap info;
  info[flutter::EncodableValue("operatingSystem")] =
      flutter::EncodableValue("windows");
  info[flutter::EncodableValue("nativeApiVersion")] =
      flutter::EncodableValue(std::int32_t{1});
  info[flutter::EncodableValue("processId")] =
      flutter::EncodableValue(static_cast<std::int64_t>(GetCurrentProcessId()));
  info[flutter::EncodableValue("is64BitProcess")] =
      flutter::EncodableValue(sizeof(void*) == 8);

  result->Success(flutter::EncodableValue(info));
}

}  // namespace

void HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& method_call,
    flutter::MethodResult<flutter::EncodableValue>* result) {
  if (method_call.method_name() == kGetInfoMethod) {
    GetPlatformInfo(method_call, result);
    return;
  }

  result->NotImplemented();
}

}  // namespace platform_handler
