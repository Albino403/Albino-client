#include "speech_synthesizer.h"

#include <Windows.h>
#include <onnxruntime_cxx_api.h>
#include <winrt/Windows.Data.Json.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/base.h>

#include <algorithm>
#include <array>
#include <cmath>
#include <fstream>
#include <iterator>
#include <random>
#include <string_view>
#include <utility>

namespace {

using winrt::Windows::Data::Json::IJsonValue;
using winrt::Windows::Data::Json::JsonArray;
using winrt::Windows::Data::Json::JsonObject;
using winrt::Windows::Data::Json::JsonValueType;

constexpr wchar_t kVoiceFile[] = L"\\voice_styles\\M3.json";
constexpr int kSteps = 8;
// More threads barely help, and a game needs the rest of the processor.
constexpr int kThreads = 2;
constexpr std::size_t kMaxPartLength = 120;
// The model is quieter than the Windows voice, so its level is raised to match.
constexpr float kTargetLevel = 0.08f;
constexpr float kMaxPeak = 0.95f;

// Loads the DLL next to the app. Windows has an older one in its own folder.
void LoadRuntime() {
  static const OrtApi* const api = []() -> const OrtApi* {
    std::wstring path(32768, L'\0');
    path.resize(GetModuleFileNameW(nullptr, path.data(),
                                   static_cast<DWORD>(path.size())));
    path.resize(path.find_last_of(L'\\') + 1);
    path += L"onnxruntime.dll";
    const HMODULE module = LoadLibraryExW(path.c_str(), nullptr,
                                          LOAD_WITH_ALTERED_SEARCH_PATH);
    if (!module) return nullptr;
    const auto get_base = reinterpret_cast<decltype(&OrtGetApiBase)>(
        reinterpret_cast<void*>(GetProcAddress(module, "OrtGetApiBase")));
    return get_base ? get_base()->GetApi(ORT_API_VERSION) : nullptr;
  }();
  if (!api) winrt::throw_hresult(HRESULT_FROM_WIN32(ERROR_MOD_NOT_FOUND));
  Ort::InitApi(api);
}

winrt::hstring ReadText(const std::wstring& path) {
  std::ifstream file(path, std::ios::binary);
  if (!file) winrt::throw_hresult(HRESULT_FROM_WIN32(ERROR_FILE_NOT_FOUND));
  const std::string text{std::istreambuf_iterator<char>(file),
                         std::istreambuf_iterator<char>()};
  return winrt::to_hstring(text);
}

void AppendNumbers(const IJsonValue& value, std::vector<float>* numbers) {
  if (value.ValueType() == JsonValueType::Array) {
    for (const auto& item : value.GetArray()) AppendNumbers(item, numbers);
  } else {
    numbers->push_back(static_cast<float>(value.GetNumber()));
  }
}

struct Tensor {
  explicit Tensor(const JsonObject& json) {
    for (const auto& size : json.GetNamedArray(L"dims")) {
      shape.push_back(static_cast<std::int64_t>(size.GetNumber()));
    }
    AppendNumbers(json.GetNamedValue(L"data"), &data);
  }

  std::vector<std::int64_t> shape;
  std::vector<float> data;
};

template <typename T>
Ort::Value View(std::vector<T>& data, const std::vector<std::int64_t>& shape) {
  static const auto memory =
      Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
  return Ort::Value::CreateTensor<T>(memory, data.data(), data.size(),
                                     shape.data(), shape.size());
}

template <std::size_t N>
Ort::Value Run(Ort::Session& session, const std::array<const char*, N>& names,
               const std::array<Ort::Value, N>& inputs, const char* output) {
  auto outputs = session.Run(Ort::RunOptions{nullptr}, names.data(),
                             inputs.data(), N, &output, 1);
  return std::move(outputs.front());
}

std::wstring Decompose(const std::wstring& text) {
  int size = NormalizeString(NormalizationKD, text.c_str(),
                             static_cast<int>(text.size()), nullptr, 0);
  while (size > 0) {
    std::wstring result(size, L'\0');
    size = NormalizeString(NormalizationKD, text.c_str(),
                           static_cast<int>(text.size()), result.data(), size);
    if (size > 0) {
      result.resize(size);
      return result;
    }
    if (GetLastError() != ERROR_INSUFFICIENT_BUFFER) break;
    // A failed call returns the negative size that it needs.
    size = -size;
  }
  winrt::throw_last_error();
}

bool Contains(std::wstring_view characters, wchar_t character) {
  return characters.find(character) != std::wstring_view::npos;
}

// Prepares text in the way the model was trained on. Tags of the model, such as
// <laugh>, are not kept: screen text must never be interpreted as markup.
std::wstring Clean(const std::wstring& text) {
  std::wstring result;
  const auto append = [&result](wchar_t character) {
    if (character == L' ' && (result.empty() || result.back() == L' ')) return;
    if (Contains(L",.!?;:'", character) && !result.empty() &&
        result.back() == L' ') {
      result.pop_back();
    }
    if (Contains(L"\"'", character) && !result.empty() &&
        result.back() == character) {
      return;
    }
    result += character;
  };
  for (const wchar_t character : Decompose(text)) {
    if ((character & 0xF800) == 0xD800 ||
        (character >= 0x2600 && character <= 0x27BF) ||
        Contains(L"\u00A9\\", character)) {
      continue;
    }
    if (character == L'@') {
      for (const wchar_t letter : std::wstring_view(L" at ")) append(letter);
    } else if (iswspace(character) ||
               Contains(L"\u00AF_[]|/#<>\u2190\u2192", character)) {
      append(L' ');
    } else if (Contains(L"\u2010\u2011\u2013\u2014", character)) {
      append(L'-');
    } else if (Contains(L"\u201C\u201D", character)) {
      append(L'"');
    } else if (Contains(L"\u2018\u2019\u00B4`", character)) {
      append(L'\'');
    } else {
      append(character);
    }
  }
  if (!result.empty() && result.back() == L' ') result.pop_back();
  return result;
}

std::vector<std::int16_t> ToSamples(const float* wave, std::size_t size) {
  float peak = 0;
  double energy = 0;
  for (std::size_t i = 0; i < size; i++) {
    peak = std::max(peak, std::abs(wave[i]));
    energy += static_cast<double>(wave[i]) * wave[i];
  }
  std::vector<std::int16_t> samples(size);
  if (peak <= 0) return samples;
  const auto level = static_cast<float>(std::sqrt(energy / size));
  const float gain = std::min(kTargetLevel / level, kMaxPeak / peak);
  std::transform(wave, wave + size, samples.begin(), [gain](float sample) {
    return static_cast<std::int16_t>(sample * gain * 32767);
  });
  return samples;
}

}  // namespace

struct SpeechSynthesizer::Model {
  explicit Model(const std::wstring& folder)
      : environment(ORT_LOGGING_LEVEL_ERROR, "speech"),
        duration(Load(folder, L"duration_predictor")),
        text_encoder(Load(folder, L"text_encoder")),
        estimator(Load(folder, L"vector_estimator")),
        vocoder(Load(folder, L"vocoder")) {
    environment.DisableTelemetryEvents();
    const auto config =
        JsonObject::Parse(ReadText(folder + L"\\onnx\\tts.json"));
    const auto audio = config.GetNamedObject(L"ae");
    const auto latent = config.GetNamedObject(L"ttl");
    const auto compression =
        static_cast<int>(latent.GetNamedNumber(L"chunk_compress_factor"));
    sample_rate = static_cast<int>(audio.GetNamedNumber(L"sample_rate"));
    frame_size = compression *
                 static_cast<int>(audio.GetNamedNumber(L"base_chunk_size"));
    channels =
        compression * static_cast<int>(latent.GetNamedNumber(L"latent_dim"));
    AppendNumbers(
        JsonArray::Parse(ReadText(folder + L"\\onnx\\unicode_indexer.json")),
        &character_ids);
    const auto voice = JsonObject::Parse(ReadText(folder + kVoiceFile));
    style = std::make_unique<Tensor>(voice.GetNamedObject(L"style_ttl"));
    duration_style =
        std::make_unique<Tensor>(voice.GetNamedObject(L"style_dp"));
  }

  Ort::Session Load(const std::wstring& folder, const wchar_t* name) {
    Ort::SessionOptions options;
    options.SetIntraOpNumThreads(kThreads);
    // Waiting threads would otherwise keep the processor busy.
    options.AddConfigEntry("session.intra_op.allow_spinning", "0");
    const auto path = folder + L"\\onnx\\" + name + L".onnx";
    return Ort::Session(environment, path.c_str(), options);
  }

  std::vector<std::int64_t> ToIds(const std::wstring& text) const {
    std::vector<std::int64_t> ids;
    for (const wchar_t character : text) {
      if (character >= character_ids.size()) continue;
      const auto id = static_cast<std::int64_t>(character_ids[character]);
      if (id >= 0) ids.push_back(id);
    }
    return ids;
  }

  Ort::Env environment;
  Ort::Session duration;
  Ort::Session text_encoder;
  Ort::Session estimator;
  Ort::Session vocoder;
  int sample_rate = 0;
  int frame_size = 0;
  int channels = 0;
  // Indexed by UTF-16 code unit. Unknown characters are negative.
  std::vector<float> character_ids;
  std::unique_ptr<Tensor> style;
  std::unique_ptr<Tensor> duration_style;
  std::mt19937 random{std::random_device{}()};
};

SpeechSynthesizer::SpeechSynthesizer(const std::wstring& model_folder) {
  LoadRuntime();
  model_ = std::make_unique<Model>(model_folder);
}

SpeechSynthesizer::~SpeechSynthesizer() = default;

int SpeechSynthesizer::sample_rate() const { return model_->sample_rate; }

std::vector<std::wstring> SpeechSynthesizer::Split(const std::wstring& text) {
  std::vector<std::wstring> parts;
  std::wstring part;
  const auto add = [&parts, &part](const std::wstring& piece) {
    if (!part.empty() && part.size() + piece.size() > kMaxPartLength) {
      parts.push_back(std::move(part));
      part.clear();
    }
    part += piece;
  };
  std::size_t start = 0;
  while (start < text.size()) {
    // A sentence ends at a mark that is followed by a space.
    std::size_t end = start;
    while (end < text.size() &&
           !(iswspace(text[end]) && end > start &&
             Contains(L".!?\u2026\u3002", text[end - 1]))) {
      end++;
    }
    while (end < text.size() && iswspace(text[end])) end++;
    while (end - start > kMaxPartLength) {
      // A sentence that is too long is cut at a space when there is one.
      const auto space = text.find_last_of(L" \n", start + kMaxPartLength - 1);
      const auto cut = space == std::wstring::npos || space <= start
                           ? start + kMaxPartLength
                           : space + 1;
      add(text.substr(start, cut - start));
      start = cut;
    }
    add(text.substr(start, end - start));
    start = end;
  }
  if (!part.empty()) parts.push_back(std::move(part));
  return parts;
}

std::vector<std::int16_t> SpeechSynthesizer::Synthesize(
    const std::wstring& text, float speed, const std::atomic<bool>& cancelled) {
  auto& model = *model_;
  auto cleaned = Clean(text);
  if (std::none_of(cleaned.begin(), cleaned.end(), iswalnum)) return {};
  if (!Contains(L".!?;:,'\")}\u3002\u300D\u300F\u3011\u3009\u300B",
                cleaned.back())) {
    cleaned += L'.';
  }
  auto ids = model.ToIds(L"<ko>" + cleaned + L"</ko>");
  const auto length = static_cast<std::int64_t>(ids.size());
  const std::vector<std::int64_t> ids_shape{1, length};
  const std::vector<std::int64_t> mask_shape{1, 1, length};
  std::vector<float> mask(ids.size(), 1.0f);
  auto& style = *model.style;
  auto& duration_style = *model.duration_style;

  const auto duration = Run<3>(
      model.duration, {"text_ids", "style_dp", "text_mask"},
      {View(ids, ids_shape), View(duration_style.data, duration_style.shape),
       View(mask, mask_shape)},
      "duration");
  const auto wave_size = static_cast<std::int64_t>(
      duration.GetTensorData<float>()[0] / speed * model.sample_rate);
  if (wave_size <= 0 || cancelled) return {};

  auto embedding = Run<3>(model.text_encoder,
                          {"text_ids", "style_ttl", "text_mask"},
                          {View(ids, ids_shape), View(style.data, style.shape),
                           View(mask, mask_shape)},
                          "text_emb");
  const auto embedding_info = embedding.GetTensorTypeAndShapeInfo();
  const auto embedding_shape = embedding_info.GetShape();
  const auto* embedding_data = embedding.GetTensorData<float>();
  std::vector<float> embedded(
      embedding_data, embedding_data + embedding_info.GetElementCount());

  // Speech is formed out of noise, a little more in every step.
  const std::int64_t frames =
      (wave_size + model.frame_size - 1) / model.frame_size;
  const std::vector<std::int64_t> latent_shape{1, model.channels, frames};
  const std::vector<std::int64_t> latent_mask_shape{1, 1, frames};
  const std::vector<std::int64_t> scalar_shape{1};
  std::vector<float> latent(static_cast<std::size_t>(model.channels * frames));
  std::normal_distribution<float> noise;
  std::generate(latent.begin(), latent.end(),
                [&] { return noise(model.random); });
  std::vector<float> latent_mask(static_cast<std::size_t>(frames), 1.0f);
  std::vector<float> steps{static_cast<float>(kSteps)};
  for (int i = 0; i < kSteps; i++) {
    if (cancelled) return {};
    std::vector<float> step{static_cast<float>(i)};
    const auto next = Run<7>(
        model.estimator,
        {"noisy_latent", "text_emb", "style_ttl", "text_mask", "latent_mask",
         "total_step", "current_step"},
        {View(latent, latent_shape), View(embedded, embedding_shape),
         View(style.data, style.shape), View(mask, mask_shape),
         View(latent_mask, latent_mask_shape), View(steps, scalar_shape),
         View(step, scalar_shape)},
        "denoised_latent");
    std::copy_n(next.GetTensorData<float>(), latent.size(), latent.begin());
  }
  if (cancelled) return {};
  const auto wave =
      Run<1>(model.vocoder, {"latent"}, {View(latent, latent_shape)}, "wav_tts");
  const auto size = std::min(wave.GetTensorTypeAndShapeInfo().GetElementCount(),
                             static_cast<std::size_t>(wave_size));
  return ToSamples(wave.GetTensorData<float>(), size);
}
