#ifndef RUNNER_SERVER_TOKEN_HANDLER_H_
#define RUNNER_SERVER_TOKEN_HANDLER_H_

#include <flutter/encodable_value.h>
#include <flutter/method_call.h>
#include <flutter/method_result.h>

// Keeps the access token of a translation server in the Windows Credential
// Manager. The token never appears in an error message.
namespace server_token_handler {

void HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& method_call,
    flutter::MethodResult<flutter::EncodableValue>* result);

}  // namespace server_token_handler

#endif  // RUNNER_SERVER_TOKEN_HANDLER_H_
