import CoreVideo
import Foundation

struct StreamStatus {
  var state = StreamOutput.State.connecting
  /// A stable code when the state is failed.
  var error: String?
  var fps = 0.0
  var bitrateKbps = 0.0
  var droppedFrames = 0
  var reconnects = 0
}

/// Composes, encodes and sends pictures and sound at a steady pace on its own
/// thread. Does not know where they come from.
final class StreamPipeline {
  /// Recorded sound arrives a little after it was played.
  private static let soundDelay = 0.1

  private let format: StreamVideoFormat
  private let output: StreamOutput
  private let requiresHardware: Bool
  private let origin: Double
  private let tracks: [StreamAudioTrack]
  private let picture: () -> CaptureSession.Frame?

  private let lock = NSLock()
  // Guarded by `lock`.
  private var current = StreamStatus()
  private var captions: StreamCaptions?
  private var preview: Data?
  private var previewWanted = false
  private var isRunning = false
  private var isStopping = false
  private var whenStopped: [() -> Void] = []

  /// `picture` returns the newest frame, from any thread. `origin` is the time that
  /// the positions on the tracks start from.
  init(
    format: StreamVideoFormat, output: StreamOutput, origin: Double, tracks: [StreamAudioTrack],
    requiresHardware: Bool = true, picture: @escaping () -> CaptureSession.Frame?
  ) {
    self.format = format
    self.output = output
    self.origin = origin
    self.tracks = tracks
    self.requiresHardware = requiresHardware
    self.picture = picture
  }

  var status: StreamStatus { lock.withLock { current } }

  func setCaptions(_ captions: StreamCaptions) { lock.withLock { self.captions = captions } }

  /// Returns a small JPEG of the picture that viewers get, or nil before the first
  /// one. Each call asks for a newer picture.
  func takePreview() -> Data? {
    lock.withLock {
      previewWanted = true
      defer { preview = nil }
      return preview
    }
  }

  func start() {
    let starts = lock.withLock {
      guard !isRunning, !isStopping else { return false }
      isRunning = true
      return true
    }
    guard starts else { return }
    let thread = Thread { [self] in run() }
    thread.name = "albino.stream"
    thread.qualityOfService = .userInteractive
    thread.start()
  }

  /// Ends the broadcast with an error that the status shows.
  func fail(_ code: String) {
    lock.withLock {
      guard current.error == nil, !isStopping else { return }
      isStopping = true
      current.state = .failed
      current.error = code
      current.fps = 0
      current.bitrateKbps = 0
    }
  }

  /// Ends the broadcast and calls `completion` on any thread, after about a second
  /// at most.
  func stop(_ completion: @escaping () -> Void) {
    let isRunning = lock.withLock {
      isStopping = true
      if self.isRunning { whenStopped.append(completion) }
      return self.isRunning
    }
    if !isRunning { completion() }
  }

  private func run() {
    // Keeps macOS from slowing the app down or going to sleep meanwhile.
    let activity = ProcessInfo.processInfo.beginActivity(
      options: [.userInitiated, .latencyCritical], reason: "Broadcast")
    do {
      try broadcast()
    } catch {
      fail((error as? StreamError)?.code ?? "stream_failed")
    }
    output.stop { [self] in
      ProcessInfo.processInfo.endActivity(activity)
      let completions = lock.withLock {
        isRunning = false
        defer { whenStopped = [] }
        return whenStopped
      }
      completions.forEach { $0() }
    }
  }

  private func broadcast() throws {
    let compositor = try StreamCompositor(width: format.width, height: format.height)
    let video = try StreamVideoEncoder(format, requiresHardware: requiresHardware) {
      [output] in output.push($0)
    }
    let audio = try StreamAudioEncoder { [output] in output.push($0) }
    var composed = try compositor.compose(nil)
    output.start()

    let fps = Double(format.fps)
    let rate = StreamAudioFormat.sampleRate
    let started = StreamClock.now - origin
    var index = Int64(started * fps)
    var audioPosition = Int64(started * rate)
    var shownFrame = 0
    var lateFrames = 0
    var report = (time: StreamClock.now, bytes: 0, frames: 0)
    var redraw = true

    while !lock.withLock({ isStopping }) {
      try autoreleasepool {
        let wait = origin + Double(index) / fps - StreamClock.now
        if wait > 0 { Thread.sleep(forTimeInterval: wait) }

        let (captions, wantsPreview) = lock.withLock {
          defer {
            self.captions = nil
            previewWanted = false
          }
          return (self.captions, previewWanted)
        }
        if let captions {
          compositor.setCaptions(captions)
          redraw = true
        }
        // A still screen sends no frames; its last picture is encoded again.
        if let frame = picture(), redraw || frame.id != shownFrame {
          composed = try compositor.compose(frame.buffer)
          shownFrame = frame.id
          redraw = false
        }
        try video.encode(composed, index: index, keyFrame: output.takeKeyFrameRequest())

        let recorded = Int64((StreamClock.now - origin - Self.soundDelay) * rate)
        while audioPosition + Int64(StreamAudioFormat.packetSize) <= recorded {
          var mix = [Float](
            repeating: 0, count: StreamAudioFormat.packetSize * StreamAudioFormat.channels)
          for track in tracks { track.mix(into: &mix, position: audioPosition) }
          try audio.encode(mix.map { max(-1, min(1, $0)) }, position: audioPosition)
          audioPosition += Int64(StreamAudioFormat.packetSize)
        }

        if wantsPreview {
          let jpeg = compositor.preview(of: composed)
          lock.withLock { preview = jpeg }
        }

        let sent = output.status
        if let error = sent.error { throw StreamError(code: error) }
        let now = StreamClock.now
        lock.withLock {
          guard current.error == nil else { return }
          current.state = sent.state
          current.droppedFrames = sent.droppedFrames + lateFrames
          current.reconnects = sent.reconnects
          let seconds = now - report.time
          if seconds >= 1 {
            current.fps = Double(sent.sentFrames - report.frames) / seconds
            current.bitrateKbps = Double(sent.sentBytes - report.bytes) * 8 / 1000 / seconds
            report = (now, sent.sentBytes, sent.sentFrames)
          }
        }

        // Skip pictures that are already in the past instead of falling behind.
        let due = Int64((now - origin) * fps)
        index += 1
        if due > index {
          if sent.state == .live { lateFrames += Int(due - index) }
          index = due
        }
      }
    }
    video.finish()
  }
}
