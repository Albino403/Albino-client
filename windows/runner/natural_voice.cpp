#include "natural_voice.h"

#include <winrt/base.h>

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <utility>
#include <vector>

#include "speech_synthesizer.h"

namespace {

using Clock = std::chrono::steady_clock;

// A removed output device never finishes playing.
constexpr auto kPlayTolerance = std::chrono::seconds(3);
constexpr auto kPlayerIdleTime = std::chrono::seconds(10);

// Maps the Windows rate of -10 to 10 to the range the model reads well.
float ToSpeed(int rate) {
  return std::clamp(1.05f * std::pow(1.07f, static_cast<float>(rate)), 0.7f,
                    2.0f);
}

struct Clip {
  bool IsPlayed() const {
    return samples.empty() || (header.dwFlags & WHDR_DONE) != 0;
  }

  std::vector<std::int16_t> samples;
  WAVEHDR header{};
};

}  // namespace

struct NaturalVoice::Job {
  bool IsCreated() const { return clips.size() == parts.size(); }

  std::wstring text;
  int rate = 0;
  std::vector<std::wstring> parts;
  // One for each part that is ready. The player keeps pointers to them.
  std::vector<std::unique_ptr<Clip>> clips;
  std::size_t queued = 0;
  bool failed = false;
  std::atomic<bool> cancelled{false};
};

NaturalVoice::NaturalVoice() = default;

NaturalVoice::~NaturalVoice() {
  {
    std::lock_guard lock(mutex_);
    Clear();
    quit_ = true;
  }
  changed_.notify_all();
  if (thread_.joinable()) thread_.join();
}

void NaturalVoice::Load(const std::wstring& model_folder) {
  std::lock_guard lock(mutex_);
  if (model_folder_ == model_folder) return;
  model_folder_ = model_folder;
  model_request_++;
  load_failed_ = false;
  if (!thread_.joinable()) thread_ = std::thread([this] { Run(); });
  changed_.notify_all();
}

void NaturalVoice::Release() {
  std::lock_guard lock(mutex_);
  Clear();
  model_folder_.clear();
  model_request_++;
  load_failed_ = false;
  changed_.notify_all();
}

bool NaturalVoice::Speak(const std::wstring& text, int rate) {
  std::lock_guard lock(mutex_);
  auto job = std::move(next_);
  if (job && (job->text != text || job->rate != rate || job->failed)) {
    job->cancelled = true;
    job = nullptr;
  }
  Clear();
  if (model_folder_.empty() || load_failed_) return false;
  current_ = job ? std::move(job) : CreateJob(text, rate);
  Play();
  changed_.notify_all();
  return true;
}

void NaturalVoice::Prepare(const std::wstring& text, int rate) {
  std::lock_guard lock(mutex_);
  if (model_folder_.empty() || load_failed_) return;
  if (next_) {
    if (next_->text == text && next_->rate == rate) return;
    next_->cancelled = true;
  }
  next_ = CreateJob(text, rate);
  changed_.notify_all();
}

void NaturalVoice::Stop() {
  std::lock_guard lock(mutex_);
  Clear();
}

NaturalVoice::State NaturalVoice::Update(std::wstring* unread) {
  std::lock_guard lock(mutex_);
  if (!current_) return State::kIdle;
  const auto& clips = current_->clips;
  const auto queued_end = clips.begin() + current_->queued;
  const auto playing =
      std::find_if(clips.begin(), queued_end,
                   [](const auto& clip) { return !clip->IsPlayed(); });
  if (playing != queued_end && Clock::now() < play_deadline_) {
    return State::kSpeaking;
  }
  if (playing != queued_end || current_->failed) {
    for (auto i = static_cast<std::size_t>(playing - clips.begin());
         i < current_->parts.size(); i++) {
      *unread += current_->parts[i];
    }
    player_failed_ = true;
    Clear();
    changed_.notify_all();
    return State::kFailed;
  }
  if (!current_->IsCreated() || current_->queued < clips.size()) {
    return State::kSpeaking;
  }
  // The next text may already be in the making, so only this one is dropped.
  FinishCurrent();
  return State::kIdle;
}

std::shared_ptr<NaturalVoice::Job> NaturalVoice::CreateJob(
    const std::wstring& text, int rate) {
  auto job = std::make_shared<Job>();
  job->text = text;
  job->rate = rate;
  job->parts = SpeechSynthesizer::Split(text);
  return job;
}

void NaturalVoice::Run() {
  winrt::init_apartment();
  {
    std::unique_ptr<SpeechSynthesizer> synthesizer;
    std::uint64_t handled_request = 0;
    std::unique_lock lock(mutex_);
    while (true) {
      while (!quit_ && model_request_ == handled_request && !player_failed_ &&
             !NeedsPlayer() && !NextWork()) {
        if (!player_) {
          changed_.wait(lock);
        } else if (changed_.wait_for(lock, kPlayerIdleTime) ==
                       std::cv_status::timeout &&
                   !current_) {
          ClosePlayer(&lock);
        }
      }
      if (quit_ || model_request_ != handled_request || player_failed_) {
        ClosePlayer(&lock);
      }
      if (quit_) break;
      if (model_request_ == handled_request) {
        if (NeedsPlayer()) {
          OpenPlayer(&lock);
        } else if (NextWork()) {
          CreateNextPart(synthesizer.get(), &lock);
        }
        continue;
      }
      handled_request = model_request_;
      const auto folder = model_folder_;
      lock.unlock();
      synthesizer = nullptr;
      try {
        if (!folder.empty()) {
          synthesizer = std::make_unique<SpeechSynthesizer>(folder);
        }
      } catch (...) {
        // Reported below. The Windows voice takes over.
      }
      lock.lock();
      if (synthesizer) {
        sample_rate_ = synthesizer->sample_rate();
      } else if (!folder.empty() && model_request_ == handled_request) {
        load_failed_ = true;
        if (current_) current_->failed = true;
        next_ = nullptr;
      }
    }
  }
  winrt::uninit_apartment();
}

void NaturalVoice::CreateNextPart(SpeechSynthesizer* synthesizer,
                                  std::unique_lock<std::mutex>* lock) {
  const auto job = NextWork();
  if (!synthesizer) {
    job->failed = true;
    return;
  }
  const auto part = job->parts[job->clips.size()];
  lock->unlock();
  auto clip = std::make_unique<Clip>();
  bool failed = false;
  try {
    clip->samples =
        synthesizer->Synthesize(part, ToSpeed(job->rate), job->cancelled);
  } catch (...) {
    // The Windows voice takes over.
    failed = true;
  }
  lock->lock();
  if (job->cancelled) return;
  if (failed) {
    job->failed = true;
    return;
  }
  job->clips.push_back(std::move(clip));
  if (job == current_) Play();
}

std::shared_ptr<NaturalVoice::Job> NaturalVoice::NextWork() const {
  if (load_failed_) return nullptr;
  for (const auto& job : {current_, next_}) {
    if (job && !job->failed && !job->IsCreated()) return job;
  }
  return nullptr;
}

bool NaturalVoice::NeedsPlayer() const {
  return !player_ && current_ && !current_->failed &&
         current_->queued < current_->clips.size();
}

void NaturalVoice::OpenPlayer(std::unique_lock<std::mutex>* lock) {
  WAVEFORMATEX format{};
  format.wFormatTag = WAVE_FORMAT_PCM;
  format.nChannels = 1;
  format.nSamplesPerSec = sample_rate_;
  format.wBitsPerSample = 16;
  format.nBlockAlign = sizeof(std::int16_t);
  format.nAvgBytesPerSec = format.nSamplesPerSec * format.nBlockAlign;
  HWAVEOUT player = nullptr;
  lock->unlock();
  const bool opened = waveOutOpen(&player, WAVE_MAPPER, &format, 0, 0,
                                  CALLBACK_NULL) == MMSYSERR_NOERROR;
  lock->lock();
  if (opened) {
    player_ = player;
    if (current_) Play();
  } else if (current_) {
    current_->failed = true;
  }
}

void NaturalVoice::ClosePlayer(std::unique_lock<std::mutex>* lock) {
  player_failed_ = false;
  if (!player_) return;
  // The output accepts no close while it still plays.
  if (current_ && current_->queued > 0) Clear();
  const auto player = std::exchange(player_, nullptr);
  lock->unlock();
  waveOutClose(player);
  lock->lock();
}

void NaturalVoice::Play() {
  if (!player_ || player_failed_) return;
  for (; current_->queued < current_->clips.size(); current_->queued++) {
    auto& clip = *current_->clips[current_->queued];
    if (clip.samples.empty()) continue;
    clip.header.lpData = reinterpret_cast<LPSTR>(clip.samples.data());
    clip.header.dwBufferLength =
        static_cast<DWORD>(clip.samples.size() * sizeof(std::int16_t));
    if (waveOutPrepareHeader(player_, &clip.header, sizeof(WAVEHDR)) !=
            MMSYSERR_NOERROR ||
        waveOutWrite(player_, &clip.header, sizeof(WAVEHDR)) !=
            MMSYSERR_NOERROR) {
      current_->failed = true;
      return;
    }
    const auto length =
        std::chrono::milliseconds(clip.samples.size() * 1000 / sample_rate_);
    play_deadline_ =
        std::max(play_deadline_, Clock::now() + kPlayTolerance) + length;
  }
}

void NaturalVoice::Clear() {
  if (player_ && current_ && current_->queued > 0) waveOutReset(player_);
  FinishCurrent();
  if (next_) next_->cancelled = true;
  next_ = nullptr;
}

void NaturalVoice::FinishCurrent() {
  play_deadline_ = {};
  if (!current_) return;
  current_->cancelled = true;
  for (const auto& clip : current_->clips) {
    if (clip->header.dwFlags & WHDR_PREPARED) {
      waveOutUnprepareHeader(player_, &clip->header, sizeof(WAVEHDR));
    }
  }
  current_ = nullptr;
}
