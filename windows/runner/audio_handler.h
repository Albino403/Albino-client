#ifndef RUNNER_AUDIO_HANDLER_H_
#define RUNNER_AUDIO_HANDLER_H_

#include <flutter/encodable_value.h>
#include <flutter/method_call.h>
#include <flutter/method_result.h>

#include <memory>

class AudioSession;

// Owns the single active system audio recording.
class AudioHandler {
 public:
  AudioHandler();
  ~AudioHandler();

  AudioHandler(const AudioHandler&) = delete;
  AudioHandler& operator=(const AudioHandler&) = delete;

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& method_call,
      flutter::MethodResult<flutter::EncodableValue>* result);

 private:
  std::unique_ptr<AudioSession> session_;
};

#endif  // RUNNER_AUDIO_HANDLER_H_
