#ifndef RUNNER_CAPTURE_TARGET_HANDLER_H_
#define RUNNER_CAPTURE_TARGET_HANDLER_H_

#include <flutter/encodable_value.h>
#include <flutter/method_call.h>
#include <flutter/method_result.h>

namespace capture_target_handler {

inline constexpr char kListTargetsMethod[] = "capture.listTargets";

void HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& method_call,
    flutter::MethodResult<flutter::EncodableValue>* result);

}  // namespace capture_target_handler

#endif  // RUNNER_CAPTURE_TARGET_HANDLER_H_
