#ifndef RUNNER_PLATFORM_HANDLER_H_
#define RUNNER_PLATFORM_HANDLER_H_

#include <flutter/encodable_value.h>
#include <flutter/method_call.h>
#include <flutter/method_result.h>

namespace platform_handler {

void HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& method_call,
    flutter::MethodResult<flutter::EncodableValue>* result);

}  // namespace platform_handler

#endif  // RUNNER_PLATFORM_HANDLER_H_
