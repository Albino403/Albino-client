#import "SpeechSynthesizer.h"

#include <dlfcn.h>

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <memory>
#include <random>
#include <stdexcept>
#include <string>
#include <utility>
#include <vector>

// The library is loaded when the voice is first used, so that the app also
// starts without it.
#define ORT_API_MANUAL_INIT
#include <onnxruntime_cxx_api.h>
#undef ORT_API_MANUAL_INIT

namespace {

constexpr int kSteps = 8;
// More threads barely help, and a game needs the rest of the processor.
constexpr int kThreads = 2;
constexpr NSUInteger kMaxPartLength = 120;
// The model is quieter than the system voice, so its level is raised to match.
constexpr float kTargetLevel = 0.08f;
constexpr float kMaxPeak = 0.95f;

const OrtApi *RuntimeApi() {
  static const OrtApi *const api = []() -> const OrtApi * {
    NSString *path = [NSBundle.mainBundle.privateFrameworksPath
        stringByAppendingPathComponent:@"libonnxruntime.dylib"];
    void *library = path ? dlopen(path.fileSystemRepresentation, RTLD_NOW | RTLD_LOCAL) : nullptr;
    if (!library) return nullptr;
    const auto get_base =
        reinterpret_cast<decltype(&OrtGetApiBase)>(dlsym(library, "OrtGetApiBase"));
    return get_base ? get_base()->GetApi(ORT_API_VERSION) : nullptr;
  }();
  return api;
}

[[noreturn]] void Fail(const char *message) { throw std::runtime_error(message); }

id ReadJson(NSString *path) {
  NSData *data = [NSData dataWithContentsOfFile:path];
  id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
  if (!json) Fail("Cannot read a file of the speech model.");
  return json;
}

double Number(id value) {
  if (![value isKindOfClass:NSNumber.class]) Fail("Expected a number in the speech model.");
  return [value doubleValue];
}

NSDictionary *Object(id value) {
  if (![value isKindOfClass:NSDictionary.class]) Fail("Expected an object in the speech model.");
  return value;
}

void AppendNumbers(id value, std::vector<float> *numbers) {
  if ([value isKindOfClass:NSArray.class]) {
    for (id item in (NSArray *)value) AppendNumbers(item, numbers);
  } else {
    numbers->push_back(static_cast<float>(Number(value)));
  }
}

struct Tensor {
  explicit Tensor(id value) {
    NSDictionary *json = Object(value);
    std::vector<float> sizes;
    AppendNumbers(json[@"dims"], &sizes);
    std::int64_t count = 1;
    for (const float size : sizes) {
      shape.push_back(static_cast<std::int64_t>(size));
      count *= shape.back();
    }
    AppendNumbers(json[@"data"], &data);
    if (count != static_cast<std::int64_t>(data.size())) Fail("Invalid voice style.");
  }

  std::vector<std::int64_t> shape;
  std::vector<float> data;
};

template <typename T>
Ort::Value View(std::vector<T> &data, const std::vector<std::int64_t> &shape) {
  static const auto memory = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
  return Ort::Value::CreateTensor<T>(memory, data.data(), data.size(), shape.data(), shape.size());
}

template <std::size_t N>
Ort::Value Run(Ort::Session &session, const std::array<const char *, N> &names,
               const std::array<Ort::Value, N> &inputs, const char *output) {
  auto outputs =
      session.Run(Ort::RunOptions{nullptr}, names.data(), inputs.data(), N, &output, 1);
  return std::move(outputs.front());
}

struct Model {
  explicit Model(NSString *folder)
      : environment(ORT_LOGGING_LEVEL_ERROR, "speech"),
        duration(Load(folder, @"duration_predictor")),
        text_encoder(Load(folder, @"text_encoder")),
        estimator(Load(folder, @"vector_estimator")),
        vocoder(Load(folder, @"vocoder")),
        random(std::random_device{}()) {
    environment.DisableTelemetryEvents();
    NSDictionary *config =
        Object(ReadJson([folder stringByAppendingPathComponent:@"onnx/tts.json"]));
    NSDictionary *audio = Object(config[@"ae"]);
    NSDictionary *latent = Object(config[@"ttl"]);
    const int compression = static_cast<int>(Number(latent[@"chunk_compress_factor"]));
    sample_rate = static_cast<int>(Number(audio[@"sample_rate"]));
    frame_size = compression * static_cast<int>(Number(audio[@"base_chunk_size"]));
    channels = compression * static_cast<int>(Number(latent[@"latent_dim"]));
    if (sample_rate <= 0 || frame_size <= 0 || channels <= 0) Fail("Invalid speech model.");
    AppendNumbers(ReadJson([folder stringByAppendingPathComponent:@"onnx/unicode_indexer.json"]),
                  &character_ids);
    NSDictionary *voice =
        Object(ReadJson([folder stringByAppendingPathComponent:@"voice_styles/M3.json"]));
    style = std::make_unique<Tensor>(voice[@"style_ttl"]);
    duration_style = std::make_unique<Tensor>(voice[@"style_dp"]);
  }

  Ort::Session Load(NSString *folder, NSString *name) {
    Ort::SessionOptions options;
    options.SetIntraOpNumThreads(kThreads);
    // Waiting threads would otherwise keep the processor busy.
    options.AddConfigEntry("session.intra_op.allow_spinning", "0");
    NSString *path =
        [folder stringByAppendingPathComponent:[NSString stringWithFormat:@"onnx/%@.onnx", name]];
    return Ort::Session(environment, path.fileSystemRepresentation, options);
  }

  std::vector<std::int64_t> ToIds(NSString *text) const {
    std::vector<std::int64_t> ids;
    for (NSUInteger i = 0; i < text.length; i++) {
      const unichar character = [text characterAtIndex:i];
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
  std::mt19937 random;
  int sample_rate = 0;
  int frame_size = 0;
  int channels = 0;
  // Indexed by UTF-16 code unit. Unknown characters are negative.
  std::vector<float> character_ids;
  std::unique_ptr<Tensor> style;
  std::unique_ptr<Tensor> duration_style;
};

bool Contains(const std::u16string &characters, unichar character) {
  return characters.find(character) != std::u16string::npos;
}

bool IsSpace(unichar character) {
  return [NSCharacterSet.whitespaceAndNewlineCharacterSet characterIsMember:character];
}

NSData *ToSamples(const float *wave, std::size_t size) {
  float peak = 0;
  double energy = 0;
  for (std::size_t i = 0; i < size; i++) {
    peak = std::max(peak, std::abs(wave[i]));
    energy += static_cast<double>(wave[i]) * wave[i];
  }
  std::vector<float> samples(size);
  if (peak > 0) {
    const auto level = static_cast<float>(std::sqrt(energy / size));
    const float gain = std::min(kTargetLevel / level, kMaxPeak / peak);
    std::transform(wave, wave + size, samples.begin(),
                   [gain](float sample) { return sample * gain; });
  }
  return [NSData dataWithBytes:samples.data() length:size * sizeof(float)];
}

NSData *Synthesize(Model &model, NSString *text, float speed, BOOL (^is_cancelled)(void)) {
  NSData *const nothing = [NSData data];
  NSString *cleaned = [SpeechSynthesizer cleanText:text];
  if ([cleaned rangeOfCharacterFromSet:NSCharacterSet.alphanumericCharacterSet].location ==
      NSNotFound) {
    return nothing;
  }
  if (!Contains(u".!?;:,'\")}\u3002\u300D\u300F\u3011\u3009\u300B",
                [cleaned characterAtIndex:cleaned.length - 1])) {
    cleaned = [cleaned stringByAppendingString:@"."];
  }
  auto ids = model.ToIds([NSString stringWithFormat:@"<ko>%@</ko>", cleaned]);
  const auto length = static_cast<std::int64_t>(ids.size());
  const std::vector<std::int64_t> ids_shape{1, length};
  const std::vector<std::int64_t> mask_shape{1, 1, length};
  std::vector<float> mask(ids.size(), 1.0f);
  auto &style = *model.style;
  auto &duration_style = *model.duration_style;

  const auto duration =
      Run<3>(model.duration, {"text_ids", "style_dp", "text_mask"},
             {View(ids, ids_shape), View(duration_style.data, duration_style.shape),
              View(mask, mask_shape)},
             "duration");
  const auto wave_size = static_cast<std::int64_t>(duration.GetTensorData<float>()[0] / speed *
                                                   model.sample_rate);
  if (wave_size <= 0 || is_cancelled()) return nothing;

  const auto embedding =
      Run<3>(model.text_encoder, {"text_ids", "style_ttl", "text_mask"},
             {View(ids, ids_shape), View(style.data, style.shape), View(mask, mask_shape)},
             "text_emb");
  const auto embedding_info = embedding.GetTensorTypeAndShapeInfo();
  const auto embedding_shape = embedding_info.GetShape();
  const auto *embedding_data = embedding.GetTensorData<float>();
  std::vector<float> embedded(embedding_data, embedding_data + embedding_info.GetElementCount());

  // Speech is formed out of noise, a little more in every step.
  const std::int64_t frames = (wave_size + model.frame_size - 1) / model.frame_size;
  const std::vector<std::int64_t> latent_shape{1, model.channels, frames};
  const std::vector<std::int64_t> latent_mask_shape{1, 1, frames};
  const std::vector<std::int64_t> scalar_shape{1};
  std::vector<float> latent(static_cast<std::size_t>(model.channels * frames));
  std::normal_distribution<float> noise;
  std::generate(latent.begin(), latent.end(), [&] { return noise(model.random); });
  std::vector<float> latent_mask(static_cast<std::size_t>(frames), 1.0f);
  std::vector<float> steps{static_cast<float>(kSteps)};
  for (int i = 0; i < kSteps; i++) {
    if (is_cancelled()) return nothing;
    std::vector<float> step{static_cast<float>(i)};
    const auto next = Run<7>(
        model.estimator,
        {"noisy_latent", "text_emb", "style_ttl", "text_mask", "latent_mask", "total_step",
         "current_step"},
        {View(latent, latent_shape), View(embedded, embedding_shape), View(style.data, style.shape),
         View(mask, mask_shape), View(latent_mask, latent_mask_shape), View(steps, scalar_shape),
         View(step, scalar_shape)},
        "denoised_latent");
    if (next.GetTensorTypeAndShapeInfo().GetElementCount() != latent.size()) {
      Fail("Unexpected output of the speech model.");
    }
    std::copy_n(next.GetTensorData<float>(), latent.size(), latent.begin());
  }
  if (is_cancelled()) return nothing;
  const auto wave = Run<1>(model.vocoder, {"latent"}, {View(latent, latent_shape)}, "wav_tts");
  const auto size = std::min(wave.GetTensorTypeAndShapeInfo().GetElementCount(),
                             static_cast<std::size_t>(wave_size));
  return ToSamples(wave.GetTensorData<float>(), size);
}

}  // namespace

@implementation SpeechSynthesizer {
  std::unique_ptr<Model> _model;
}

+ (BOOL)isRuntimeAvailable {
  return RuntimeApi() != nullptr;
}

+ (NSArray<NSString *> *)splitText:(NSString *)text {
  NSMutableArray<NSString *> *parts = [NSMutableArray array];
  NSMutableString *part = [NSMutableString string];
  void (^add)(NSRange) = ^(NSRange range) {
    if (part.length > 0 && part.length + range.length > kMaxPartLength) {
      [parts addObject:[part copy]];
      [part setString:@""];
    }
    [part appendString:[text substringWithRange:range]];
  };
  NSUInteger start = 0;
  while (start < text.length) {
    // A sentence ends at a mark that is followed by a space.
    NSUInteger end = start;
    while (end < text.length &&
           !(IsSpace([text characterAtIndex:end]) && end > start &&
             Contains(u".!?\u2026\u3002", [text characterAtIndex:end - 1]))) {
      end++;
    }
    while (end < text.length && IsSpace([text characterAtIndex:end])) end++;
    while (end - start > kMaxPartLength) {
      // A sentence that is too long is cut at a space when there is one.
      const NSRange space =
          [text rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet
                                options:NSBackwardsSearch
                                  range:NSMakeRange(start, kMaxPartLength)];
      NSUInteger cut = space.location == NSNotFound || space.location <= start
                           ? start + kMaxPartLength
                           : space.location + 1;
      // Never between the two halves of a character.
      if (CFStringIsSurrogateLowCharacter([text characterAtIndex:cut])) cut--;
      add(NSMakeRange(start, cut - start));
      start = cut;
    }
    add(NSMakeRange(start, end - start));
    start = end;
  }
  if (part.length > 0) [parts addObject:[part copy]];
  return parts;
}

// Tags of the model, such as <laugh>, are not kept: screen text must never be
// interpreted as markup.
+ (NSString *)cleanText:(NSString *)text {
  __block std::u16string result;
  void (^append)(unichar) = ^(unichar character) {
    if (character == u' ' && (result.empty() || result.back() == u' ')) return;
    if (Contains(u",.!?;:'", character) && !result.empty() && result.back() == u' ') {
      result.pop_back();
    }
    if (Contains(u"\"'", character) && !result.empty() && result.back() == character) return;
    result += static_cast<char16_t>(character);
  };
  NSString *decomposed = text.decomposedStringWithCompatibilityMapping;
  for (NSUInteger i = 0; i < decomposed.length; i++) {
    const unichar character = [decomposed characterAtIndex:i];
    if ((character & 0xF800) == 0xD800 || (character >= 0x2600 && character <= 0x27BF) ||
        Contains(u"\u00A9\\", character)) {
      continue;
    }
    if (character == u'@') {
      for (const char16_t letter : std::u16string(u" at ")) append(letter);
    } else if (IsSpace(character) || Contains(u"\u00AF_[]|/#<>\u2190\u2192", character)) {
      append(u' ');
    } else if (Contains(u"\u2010\u2011\u2013\u2014", character)) {
      append(u'-');
    } else if (Contains(u"\u201C\u201D", character)) {
      append(u'"');
    } else if (Contains(u"\u2018\u2019\u00B4`", character)) {
      append(u'\'');
    } else {
      append(character);
    }
  }
  if (!result.empty() && result.back() == u' ') result.pop_back();
  return [NSString stringWithCharacters:reinterpret_cast<const unichar *>(result.data())
                                 length:result.size()];
}

- (nullable instancetype)initWithModelFolder:(NSString *)folder {
  self = [super init];
  if (!self) return nil;
  const OrtApi *api = RuntimeApi();
  if (!api) return nil;
  try {
    Ort::InitApi(api);
    _model = std::make_unique<Model>(folder);
  } catch (...) {
    // The caller uses the system voice instead.
    return nil;
  }
  return self;
}

- (double)sampleRate {
  return _model->sample_rate;
}

- (nullable NSData *)synthesizeText:(NSString *)text
                              speed:(float)speed
                        isCancelled:(BOOL (^)(void))isCancelled {
  try {
    return Synthesize(*_model, text, speed, isCancelled);
  } catch (...) {
    return nil;
  }
}

@end
