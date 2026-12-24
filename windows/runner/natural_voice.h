#ifndef RUNNER_NATURAL_VOICE_H_
#define RUNNER_NATURAL_VOICE_H_

#include <Windows.h>
#include <mmsystem.h>

#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <memory>
#include <mutex>
#include <string>
#include <thread>

class SpeechSynthesizer;

// Creates and plays speech on its own thread, so that no method waits for the
// model. The model is in memory only between Load and Release.
class NaturalVoice {
 public:
  enum class State { kIdle, kSpeaking, kFailed };

  NaturalVoice();
  ~NaturalVoice();

  NaturalVoice(const NaturalVoice&) = delete;
  NaturalVoice& operator=(const NaturalVoice&) = delete;

  void Load(const std::wstring& model_folder);
  void Release();

  // Replaces what is being read. Returns false when the model is unavailable.
  bool Speak(const std::wstring& text, int rate);

  // Creates the speech of the text that is probably read next.
  void Prepare(const std::wstring& text, int rate);

  void Stop();

  // After a failure, `unread` receives the text that was not played.
  State Update(std::wstring* unread);

 private:
  struct Job;

  static std::shared_ptr<Job> CreateJob(const std::wstring& text, int rate);

  void Run();
  void CreateNextPart(SpeechSynthesizer* synthesizer,
                      std::unique_lock<std::mutex>* lock);
  // Opening and closing the output takes long enough to be seen, so only the
  // thread does it, without holding the mutex.
  void OpenPlayer(std::unique_lock<std::mutex>* lock);
  void ClosePlayer(std::unique_lock<std::mutex>* lock);
  // The methods below expect the caller to hold the mutex.
  std::shared_ptr<Job> NextWork() const;
  bool NeedsPlayer() const;
  void Play();
  void FinishCurrent();
  void Clear();

  std::mutex mutex_;
  std::condition_variable changed_;
  std::wstring model_folder_;
  // Counts loads and releases. The folder alone does not tell that a failed
  // model was released and requested again.
  std::uint64_t model_request_ = 0;
  bool load_failed_ = false;
  bool quit_ = false;
  std::shared_ptr<Job> current_;
  std::shared_ptr<Job> next_;
  int sample_rate_ = 0;
  // Stays open between texts, so that the next one starts at once.
  HWAVEOUT player_ = nullptr;
  bool player_failed_ = false;
  std::chrono::steady_clock::time_point play_deadline_;
  // Started by the first Load and declared last, after all that it uses.
  std::thread thread_;
};

#endif  // RUNNER_NATURAL_VOICE_H_
