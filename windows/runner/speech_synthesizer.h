#ifndef RUNNER_SPEECH_SYNTHESIZER_H_
#define RUNNER_SPEECH_SYNTHESIZER_H_

#include <atomic>
#include <cstdint>
#include <memory>
#include <string>
#include <vector>

// Turns Korean text into speech with the Supertonic 3 model and its M3 voice.
// Everything runs on this computer. Methods throw an exception on failure.
class SpeechSynthesizer {
 public:
  // Loads the model, which takes about 470 MB of memory, from a folder that has
  // the `onnx` and `voice_styles` folders of the model.
  explicit SpeechSynthesizer(const std::wstring& model_folder);
  ~SpeechSynthesizer();

  SpeechSynthesizer(const SpeechSynthesizer&) = delete;
  SpeechSynthesizer& operator=(const SpeechSynthesizer&) = delete;

  // Splits a text at sentence ends into parts short enough for the model.
  static std::vector<std::wstring> Split(const std::wstring& text);

  // Returns mono 16-bit samples, or nothing when `cancelled` becomes true or
  // the text has nothing to read.
  std::vector<std::int16_t> Synthesize(const std::wstring& text, float speed,
                                       const std::atomic<bool>& cancelled);

  int sample_rate() const;

 private:
  struct Model;

  std::unique_ptr<Model> model_;
};

#endif  // RUNNER_SPEECH_SYNTHESIZER_H_
