#ifndef RUNNER_SPEECH_HANDLER_H_
#define RUNNER_SPEECH_HANDLER_H_

#include <flutter/encodable_value.h>
#include <flutter/method_call.h>
#include <flutter/method_result.h>
#include <unknwn.h>
#include <winrt/base.h>

#include <cstdint>
#include <string>

#include "natural_voice.h"

struct ISpVoice;

// Reads one Korean text at a time, with the natural voice when its model is
// loaded and otherwise with a voice installed in Windows.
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
  void SpeakWithWindows(const std::wstring& text, std::int32_t rate);
  void StopWindows() noexcept;

  NaturalVoice natural_voice_;
  // The rate of the latest text, for when the Windows voice has to take over.
  std::int32_t rate_ = 0;
  winrt::com_ptr<ISpVoice> voice_;
};

#endif  // RUNNER_SPEECH_HANDLER_H_
