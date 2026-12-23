#ifndef RUNNER_STREAM_HANDLER_H_
#define RUNNER_STREAM_HANDLER_H_

#include <flutter/encodable_value.h>
#include <flutter/method_call.h>
#include <flutter/method_result.h>

#include <memory>
#include <thread>

class StreamSession;

// Owns the single active broadcast.
class StreamHandler {
 public:
  StreamHandler();
  ~StreamHandler();

  StreamHandler(const StreamHandler&) = delete;
  StreamHandler& operator=(const StreamHandler&) = delete;

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& method_call,
      flutter::MethodResult<flutter::EncodableValue>* result);

 private:
  void Start(const flutter::EncodableValue* arguments,
             flutter::MethodResult<flutter::EncodableValue>* result);
  void SetCaptions(const flutter::EncodableValue* arguments,
                   flutter::MethodResult<flutter::EncodableValue>* result);
  void Status(flutter::MethodResult<flutter::EncodableValue>* result);
  void Stop();

  std::unique_ptr<StreamSession> session_;
  // Closes the previous broadcast without blocking the window.
  std::thread closing_;
};

#endif  // RUNNER_STREAM_HANDLER_H_
