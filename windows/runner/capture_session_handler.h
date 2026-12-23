#ifndef RUNNER_CAPTURE_SESSION_HANDLER_H_
#define RUNNER_CAPTURE_SESSION_HANDLER_H_

#include <flutter/encodable_value.h>
#include <flutter/method_call.h>
#include <flutter/method_result.h>

#include <cstdint>
#include <memory>

// Hides this process's windows, including the overlay, from monitor capture so
// that translated text is not recognized again. Windows can appear at any time,
// so this runs repeatedly while a monitor is captured.
bool SetOwnWindowsExcluded(bool excluded);

class CaptureSession;

// Owns the single active Windows Graphics Capture session.
class CaptureSessionHandler {
 public:
  CaptureSessionHandler();
  ~CaptureSessionHandler();

  CaptureSessionHandler(const CaptureSessionHandler&) = delete;
  CaptureSessionHandler& operator=(const CaptureSessionHandler&) = delete;

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& method_call,
      flutter::MethodResult<flutter::EncodableValue>* result);

 private:
  void Start(const flutter::EncodableValue* arguments,
             flutter::MethodResult<flutter::EncodableValue>* result);
  void ReadFrame(const flutter::EncodableValue* arguments,
                 flutter::MethodResult<flutter::EncodableValue>* result);
  void ReadGray(const flutter::EncodableValue* arguments,
                flutter::MethodResult<flutter::EncodableValue>* result);
  void Stop();

  std::unique_ptr<CaptureSession> session_;
  // Kept across sessions so that a frame ID never repeats while the app runs.
  std::int64_t last_frame_id_ = 0;
};

#endif  // RUNNER_CAPTURE_SESSION_HANDLER_H_
