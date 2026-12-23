#ifndef RUNNER_SPEECH_HANDLER_H_
#define RUNNER_SPEECH_HANDLER_H_

#include <flutter/encodable_value.h>
#include <flutter/method_call.h>
#include <flutter/method_result.h>
#include <unknwn.h>
#include <winrt/base.h>

struct ISpVoice;

// Reads one Korean text at a time with a voice installed in Windows.
class SpeechHandler {
 public:
  SpeechHandler();
  ~SpeechHandler();

  SpeechHandler(const SpeechHandler&) = delete;
  SpeechHandler& operator=(const SpeechHandler&) = delete;

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& method_call,
      flutter::MethodResult<flutter::EncodableValue>* result);

 private:
  void Stop() noexcept;

  winrt::com_ptr<ISpVoice> voice_;
};

#endif  // RUNNER_SPEECH_HANDLER_H_
