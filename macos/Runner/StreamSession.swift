import Foundation

/// One broadcast of a window or display, separate from the capture used for
/// translation. Used on the main thread.
final class StreamSession {
  struct Settings {
    var target: CaptureTargetID
    var format: StreamVideoFormat
    var microphone: Bool
    var address: RtmpAddress
    var key: String
  }

  private static let checkInterval = 0.25
  private static let checksPerSoundCheck = 4

  private let target: CaptureTargetID
  private let capture: CaptureSession
  private let pipeline: StreamPipeline
  private let sound: StreamAudioTrack
  private let microphone: StreamAudioTrack?
  private let sources: [StreamSoundSource]
  private var timer: Timer?
  private var checks = 0
  private var isStopped = false

  /// Whether the window is minimized, hidden or on another space, and therefore
  /// sends no new picture.
  private(set) var isMinimized = false

  init(_ settings: Settings) {
    let origin = StreamClock.now
    let sound = StreamAudioTrack(origin: origin)
    let microphone = settings.microphone ? StreamAudioTrack(origin: origin) : nil
    let capture = CaptureSession(
      target: settings.target, lastFrameId: 0, framesPerSecond: settings.format.fps,
      showsCursor: true)
    target = settings.target
    self.sound = sound
    self.microphone = microphone
    self.capture = capture
    sources =
      [StreamSystemSound(track: sound)] + (microphone.map { [StreamMicrophone(track: $0)] } ?? [])
    pipeline = StreamPipeline(
      format: settings.format,
      output: StreamOutput(
        address: settings.address, key: settings.key, format: settings.format),
      origin: origin, tracks: [sound] + (microphone.map { [$0] } ?? [])
    ) { [weak capture] in capture?.latestFrame }
  }

  func start() {
    capture.start { [weak self] started in
      guard let self, !self.isStopped else { return }
      guard started else {
        self.fail(CaptureHandler.problem(with: self.target)?.code ?? "stream_capture_failed")
        return
      }
      self.pipeline.start()
    }
    let timer = Timer(timeInterval: Self.checkInterval, repeats: true) { [weak self] _ in
      self?.check()
    }
    // Also while the user drags or scrolls something.
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer
    check()
  }

  func setCaptions(_ captions: StreamCaptions) { pipeline.setCaptions(captions) }

  func takePreview() -> Data? { pipeline.takePreview() }

  var status: [String: Any] {
    let status = pipeline.status
    var map: [String: Any] = [
      "state": status.state.rawValue, "fps": status.fps, "bitrateKbps": status.bitrateKbps,
      "droppedFrames": status.droppedFrames, "reconnects": status.reconnects,
      "sound": sound.isAvailable, "microphone": microphone?.isAvailable ?? false,
      "minimized": isMinimized,
    ]
    map["error"] = status.error
    return map
  }

  /// Calls `completion` on any thread, after about a second at most.
  func stop(_ completion: @escaping () -> Void) {
    release()
    pipeline.stop(completion)
  }

  private func release() {
    isStopped = true
    timer?.invalidate()
    timer = nil
    capture.stop()
    sources.forEach { $0.stop() }
  }

  private func fail(_ code: String) {
    pipeline.fail(code)
    release()
  }

  private func check() {
    if pipeline.status.error != nil { return release() }
    if let problem = CaptureHandler.problem(with: target) { return fail(problem.code) }
    if capture.hasFailed { return fail("stream_capture_failed") }
    if case .window(let id) = target { isMinimized = WindowInfo.find(id)?.isOnScreen != true }
    if !isMinimized { capture.updateSize() }
    if checks % Self.checksPerSoundCheck == 0 { sources.forEach { $0.check() } }
    checks += 1
  }
}
