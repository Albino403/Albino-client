import CoreMedia
import Foundation
import ScreenCaptureKit

/// Records what programs play, without a picture.
final class SoundRecorder: NSObject, SCStreamOutput, SCStreamDelegate {
  private let configuration = SCStreamConfiguration()
  private let receive: (CMSampleBuffer) -> Void
  private let queue = DispatchQueue(label: "albino.sound", qos: .userInitiated)
  private var stream: SCStream?

  private let lock = NSLock()
  // Guarded by `lock`.
  private var lost = false

  /// `receive` gets samples from -1 to 1 on a queue of the recorder.
  init(
    sampleRate: Int, channels: Int, excludesOwnSound: Bool,
    receive: @escaping (CMSampleBuffer) -> Void
  ) {
    self.receive = receive
    configuration.capturesAudio = true
    configuration.excludesCurrentProcessAudio = excludesOwnSound
    configuration.sampleRate = sampleRate
    configuration.channelCount = channels
    // The picture is not used, so it is as small and rare as possible.
    configuration.width = 2
    configuration.height = 2
    configuration.minimumFrameInterval = CMTime(value: 1, timescale: 1)
  }

  deinit { stream?.stopCapture(completionHandler: nil) }

  /// Whether macOS ended the recording.
  var isLost: Bool { lock.withLock { lost } }

  /// Calls `completion` on the main thread with whether the recording runs.
  func start(completion: @escaping (Bool) -> Void) {
    SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: false) {
      [weak self] content, _ in
      DispatchQueue.main.async {
        // macOS records sound only together with a display.
        guard let self, let display = content?.displays.first else {
          completion(false)
          return
        }
        self.open(display, completion: completion)
      }
    }
  }

  func stop() {
    stream?.stopCapture(completionHandler: nil)
    stream = nil
  }

  private func open(_ display: SCDisplay, completion: @escaping (Bool) -> Void) {
    let filter = SCContentFilter(display: display, excludingWindows: [])
    let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
    do {
      try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
      // Without a receiver macOS logs an error for every picture.
      try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
    } catch {
      completion(false)
      return
    }
    self.stream = stream
    stream.startCapture { error in
      DispatchQueue.main.async { completion(error == nil) }
    }
  }

  func stream(
    _ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType
  ) {
    if type == .audio, sample.isValid { receive(sample) }
  }

  func stream(_ stream: SCStream, didStopWithError error: Error) {
    lock.withLock { lost = true }
  }
}
