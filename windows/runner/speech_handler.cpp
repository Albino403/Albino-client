#include "speech_handler.h"

#include <sapi.h>

#include <cstdint>
#include <string>
#include <variant>

namespace {

using flutter::EncodableValue;

constexpr char kLoadMethod[] = "speech.load";
constexpr char kReleaseMethod[] = "speech.release";
constexpr char kSpeakMethod[] = "speech.speak";
constexpr char kPrepareMethod[] = "speech.prepare";
constexpr char kStopMethod[] = "speech.stop";
constexpr char kIsSpeakingMethod[] = "speech.isSpeaking";
constexpr std::size_t kMaxTextLength = 1000;
constexpr std::int32_t kMaxRate = 10;
constexpr HRESULT kNoKoreanVoice = HRESULT_FROM_WIN32(ERROR_NOT_FOUND);

winrt::com_ptr<ISpVoice> CreateKoreanVoice() {
  const auto category = winrt::create_instance<ISpObjectTokenCategory>(
      __uuidof(SpObjectTokenCategory));
  winrt::check_hresult(category->SetId(SPCAT_VOICES, FALSE));
  winrt::com_ptr<IEnumSpObjectTokens> tokens;
  // 412 is the hexadecimal language id of ko-KR.
  winrt::check_hresult(
      category->EnumTokens(L"Language=412", nullptr, tokens.put()));
  winrt::com_ptr<ISpObjectToken> token;
  if (tokens->Next(1, token.put(), nullptr) != S_OK) {
    winrt::throw_hresult(kNoKoreanVoice);
  }
  auto voice = winrt::create_instance<ISpVoice>(__uuidof(SpVoice));
  winrt::check_hresult(voice->SetVoice(token.get()));
  return voice;
}

template <typename T>
const T* Find(const flutter::EncodableMap* map, const char* key) {
  if (!map) return nullptr;
  const auto item = map->find(EncodableValue(key));
  return item == map->end() ? nullptr : std::get_if<T>(&item->second);
}

}  // namespace

SpeechHandler::SpeechHandler() = default;

SpeechHandler::~SpeechHandler() { StopWindows(); }

void SpeechHandler::SpeakWithWindows(const std::wstring& text,
                                     std::int32_t rate) {
  if (!voice_) voice_ = CreateKoreanVoice();
  winrt::check_hresult(voice_->SetRate(rate));
  // Screen text must never be interpreted as speech markup.
  winrt::check_hresult(voice_->Speak(
      text.c_str(), SPF_ASYNC | SPF_PURGEBEFORESPEAK | SPF_IS_NOT_XML,
      nullptr));
}

void SpeechHandler::StopWindows() noexcept {
  if (voice_) {
    voice_->Speak(nullptr, SPF_ASYNC | SPF_PURGEBEFORESPEAK, nullptr);
  }
}

void SpeechHandler::HandleMethodCall(
    const flutter::MethodCall<EncodableValue>& method_call,
    flutter::MethodResult<EncodableValue>* result) {
  const auto& method = method_call.method_name();
  try {
    const auto* arguments = method_call.arguments();
    const auto* map =
        arguments ? std::get_if<flutter::EncodableMap>(arguments) : nullptr;
    if (method == kLoadMethod) {
      const auto* folder = Find<std::string>(map, "modelFolder");
      if (!folder || folder->empty()) {
        result->Error("invalid_speech_model", "Expected a model folder.");
        return;
      }
      natural_voice_.Load(std::wstring(winrt::to_hstring(*folder)));
      result->Success();
    } else if (method == kReleaseMethod) {
      natural_voice_.Release();
      result->Success();
    } else if (method == kSpeakMethod || method == kPrepareMethod) {
      const auto* utf8 = Find<std::string>(map, "text");
      const auto* rate = Find<std::int32_t>(map, "rate");
      const std::wstring text =
          utf8 ? std::wstring(winrt::to_hstring(*utf8)) : std::wstring();
      if (text.empty() || text.size() > kMaxTextLength) {
        result->Error("invalid_speech_text", "Expected a short text.");
        return;
      }
      if (!rate || *rate < -kMaxRate || *rate > kMaxRate) {
        result->Error("invalid_speech_rate", "Expected a rate of -10 to 10.");
        return;
      }
      if (method == kPrepareMethod) {
        natural_voice_.Prepare(text, *rate);
      } else {
        rate_ = *rate;
        StopWindows();
        if (!natural_voice_.Speak(text, rate_)) SpeakWithWindows(text, rate_);
      }
      result->Success();
    } else if (method == kStopMethod) {
      natural_voice_.Stop();
      StopWindows();
      result->Success();
    } else if (method == kIsSpeakingMethod) {
      std::wstring unread;
      const auto state = natural_voice_.Update(&unread);
      if (state == NaturalVoice::State::kSpeaking) {
        result->Success(EncodableValue(true));
        return;
      }
      if (state == NaturalVoice::State::kFailed && !unread.empty()) {
        SpeakWithWindows(unread, rate_);
      }
      const bool speaking = voice_ && voice_->WaitUntilDone(0) == S_FALSE;
      if (voice_ && !speaking) {
        // Asynchronous failures, such as a missing output, appear only here.
        SPVOICESTATUS status{};
        winrt::check_hresult(voice_->GetStatus(&status, nullptr));
        winrt::check_hresult(status.hrLastResult);
      }
      result->Success(EncodableValue(speaking));
    } else {
      result->NotImplemented();
    }
  } catch (const winrt::hresult_error& error) {
    // A new voice picks up a changed output device or a newly added language.
    voice_ = nullptr;
    result->Error(error.code() == kNoKoreanVoice ? "speech_voice_missing"
                                                 : "speech_failed",
                  "Windows speech failed.",
                  EncodableValue(static_cast<std::int64_t>(error.code())));
  }
}
