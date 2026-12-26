import AVFoundation

/// Creates speech from text. Used by one thread at a time.
protocol SpeechCreator: AnyObject {
  var sampleRate: Double { get }
  /// Mono 32-bit float samples, or nil on failure.
  func synthesize(_ text: String, speed: Float, isCancelled: @escaping () -> Bool) -> Data?
}

extension SpeechSynthesizer: SpeechCreator {}

/// Plays the parts of a text one after another.
protocol SpeechPlayer: AnyObject {
  /// Queues samples and calls `finished` on the main thread after they were
  /// heard. Returns false without a working output.
  func play(_ samples: Data, sampleRate: Double, finished: @escaping () -> Void) -> Bool
  /// Drops everything that is queued.
  func stop()
  /// Gives the output back.
  func close()
}

/// Reads with the natural voice. Creates speech on its own thread, so that no
/// method waits for the model, which is in memory only between load and release.
///
/// All methods must be called on the main thread.
final class NaturalVoice {
  enum State: Equatable {
    case idle, speaking
    /// With the text that was not played.
    case failed(unread: String)
  }

  private final class Job {
    let text: String
    let rate: Int
    let parts: [String]
    /// One for each part that is ready.
    var clips: [Data] = []
    var queued = 0
    var played = 0
    var failed = false

    private let lock = NSLock()
    private var cancelled = false
    var isCancelled: Bool { lock.withLock { cancelled } }
    func cancel() { lock.withLock { cancelled = true } }

    var isCreated: Bool { clips.count == parts.count }

    init(_ text: String, rate: Int) {
      self.text = text
      self.rate = rate
      parts = SpeechSynthesizer.split(text)
    }
  }

  /// A removed output device never finishes playing.
  private static let playTolerance: TimeInterval = 3
  private static let playerIdleTime: TimeInterval = 10

  private let load: (String) -> SpeechCreator?
  private let player: SpeechPlayer
  private let queue = DispatchQueue(label: "albino.naturalVoice", qos: .userInitiated)
  /// Used only on `queue`.
  private var creator: SpeechCreator?
  private var sampleRate: Double = 0
  private var modelFolder = ""
  /// Counts loads and releases, so that late answers are dropped.
  private var request = 0
  private var loadFailed = false
  private var creating = false
  private var current: Job?
  private var next: Job?
  private var playDeadline: TimeInterval = 0
  private var idleClose: DispatchWorkItem?

  init(
    player: SpeechPlayer = EnginePlayer(),
    load: @escaping (String) -> SpeechCreator? = { SpeechSynthesizer(modelFolder: $0) }
  ) {
    self.player = player
    self.load = load
  }

  func load(_ folder: String) {
    guard modelFolder != folder else { return }
    changeModel(folder)
  }

  func release() {
    clear()
    player.close()
    guard !modelFolder.isEmpty else { return }
    changeModel("")
  }

  /// Replaces what is being read. Returns false when the model is unavailable.
  func speak(_ text: String, rate: Int) -> Bool {
    var job: Job?
    if let next, next.text == text, next.rate == rate, !next.failed {
      job = next
      self.next = nil
    }
    clear()
    guard !modelFolder.isEmpty, !loadFailed else { return false }
    idleClose?.cancel()
    current = job ?? Job(text, rate: rate)
    play()
    createNextPart()
    return true
  }

  /// Creates the speech of the text that is probably read next.
  func prepare(_ text: String, rate: Int) {
    guard !modelFolder.isEmpty, !loadFailed else { return }
    if let next, next.text == text, next.rate == rate { return }
    next?.cancel()
    next = Job(text, rate: rate)
    createNextPart()
  }

  func stop() { clear() }

  /// Must be called while something is read. After a failure the system voice
  /// has to read the rest.
  func update(now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> State {
    guard let current else { return .idle }
    let playing = current.played < current.queued
    if playing && now < playDeadline { return .speaking }
    if playing || current.failed {
      let unread = current.parts[current.played...].joined()
      clear()
      player.close()
      return .failed(unread: unread)
    }
    guard current.isCreated, current.queued == current.clips.count else { return .speaking }
    // The next text may already be in the making, so only this one is dropped.
    self.current = nil
    closeWhenIdle()
    return .idle
  }

  private func changeModel(_ folder: String) {
    modelFolder = folder
    loadFailed = false
    request += 1
    let handled = request
    queue.async { [weak self] in
      guard let self else { return }
      // Never two models in memory.
      self.creator = nil
      self.creator = folder.isEmpty ? nil : self.load(folder)
      let sampleRate = self.creator?.sampleRate
      DispatchQueue.main.async {
        guard handled == self.request, !folder.isEmpty else { return }
        if let sampleRate {
          self.sampleRate = sampleRate
        } else {
          self.loadFailed = true
          self.current?.failed = true
          self.next = nil
        }
      }
    }
  }

  private func createNextPart() {
    guard !creating, !loadFailed,
      let job = [current, next].compactMap({ $0 }).first(where: { !$0.failed && !$0.isCreated })
    else { return }
    creating = true
    let part = job.parts[job.clips.count]
    queue.async { [weak self] in
      guard let self else { return }
      let samples = self.creator?.synthesize(part, speed: Self.speed(for: job.rate)) {
        job.isCancelled
      }
      DispatchQueue.main.async {
        self.creating = false
        if !job.isCancelled {
          if let samples {
            job.clips.append(samples)
            if job === self.current { self.play() }
          } else {
            job.failed = true
          }
        }
        self.createNextPart()
      }
    }
  }

  private func play() {
    guard let job = current else { return }
    while job.queued < job.clips.count, !job.failed {
      let clip = job.clips[job.queued]
      job.queued += 1
      guard !clip.isEmpty else {
        finishPart(of: job)
        continue
      }
      let seconds = Double(clip.count / MemoryLayout<Float>.size) / sampleRate
      playDeadline =
        max(playDeadline, ProcessInfo.processInfo.systemUptime + Self.playTolerance) + seconds
      let queued = player.play(clip, sampleRate: sampleRate) { [weak self, weak job] in
        if let self, let job { self.finishPart(of: job) }
      }
      if !queued { job.failed = true }
    }
  }

  private func finishPart(of job: Job) {
    job.played += 1
  }

  private func clear() {
    if let current, current.queued > 0 { player.stop() }
    playDeadline = 0
    current?.cancel()
    current = nil
    next?.cancel()
    next = nil
    closeWhenIdle()
  }

  /// The output stays open between texts, so that the next one starts at once.
  private func closeWhenIdle() {
    idleClose?.cancel()
    let close = DispatchWorkItem { [weak self] in
      if let self, self.current == nil { self.player.close() }
    }
    idleClose = close
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.playerIdleTime, execute: close)
  }

  /// Maps the Windows rate of -10 to 10 to the range the model reads well.
  static func speed(for rate: Int) -> Float {
    min(max(1.05 * powf(1.07, Float(rate)), 0.7), 2)
  }
}

/// Plays through the current output device.
final class EnginePlayer: SpeechPlayer {
  private var engine: AVAudioEngine?
  private var node: AVAudioPlayerNode?
  private var format: AVAudioFormat?

  func play(_ samples: Data, sampleRate: Double, finished: @escaping () -> Void) -> Bool {
    // A changed output device stops the engine. A new one follows the change.
    if engine?.isRunning != true || format?.sampleRate != sampleRate { close() }
    if engine == nil && !open(sampleRate: sampleRate) { return false }
    let count = samples.count / MemoryLayout<Float>.size
    guard let node, let format,
      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
      let channel = buffer.floatChannelData?[0]
    else { return false }
    buffer.frameLength = AVAudioFrameCount(count)
    _ = samples.copyBytes(
      to: UnsafeMutableRawBufferPointer(start: channel, count: count * MemoryLayout<Float>.size))
    node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { _ in
      DispatchQueue.main.async(execute: finished)
    }
    node.play()
    return true
  }

  func stop() { node?.stop() }

  func close() {
    node?.stop()
    engine?.stop()
    node = nil
    engine = nil
    format = nil
  }

  private func open(sampleRate: Double) -> Bool {
    guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else {
      return false
    }
    let engine = AVAudioEngine()
    // Without an output device the engine would raise an exception.
    guard engine.outputNode.outputFormat(forBus: 0).channelCount > 0 else { return false }
    let node = AVAudioPlayerNode()
    engine.attach(node)
    engine.connect(node, to: engine.mainMixerNode, format: format)
    do {
      try engine.start()
    } catch {
      return false
    }
    self.engine = engine
    self.node = node
    self.format = format
    return true
  }
}
