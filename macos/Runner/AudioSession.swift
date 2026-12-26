import CoreMedia
import Foundation
import ScreenCaptureKit

/// Records what other programs play as 16 kHz mono PCM, in memory only.
final class AudioSession: NSObject, SCStreamOutput, SCStreamDelegate {
  private static let sampleRate = 16000
  private static let bytesPerSample = 2
  /// Long enough to survive a slow UI frame between two reads. It also keeps one
  /// read below the server's limit of 64000 bytes.
  private static let maxBytes = sampleRate * bytesPerSample
  private static let maxSilence: TimeInterval = 1

  private let queue = DispatchQueue(label: "albino.audio", qos: .userInitiated)
  private var stream: SCStream?
  private var lastRead = ProcessInfo.processInfo.systemUptime

  private let lock = NSLock()
  // Guarded by `lock`.
  private var pcm = Data()
  private var lost = false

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

  /// Returns the sound since the last call.
  func read(now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Data {
    let sound = lock.withLock {
      defer { pcm = Data() }
      return pcm
    }
    defer { lastRead = now }
    guard sound.isEmpty else { return sound }
    // The server needs silence to know that a sentence has ended.
    let silence = min(max(now - lastRead, 0), Self.maxSilence)
    return Data(count: Int(silence * Double(Self.sampleRate)) * Self.bytesPerSample)
  }

  /// Adds samples from -1 to 1. Drops the oldest sound when nobody reads it.
  func append(_ samples: UnsafeBufferPointer<Float>) {
    var bytes = Data(capacity: samples.count * Self.bytesPerSample)
    for sample in samples {
      let value = Int16((max(-1, min(1, sample)) * Float(Int16.max)).rounded())
      withUnsafeBytes(of: value.littleEndian) { bytes.append(contentsOf: $0) }
    }
    lock.withLock {
      pcm.append(bytes)
      if pcm.count > Self.maxBytes { pcm = Data(pcm.suffix(Self.maxBytes)) }
    }
  }

  private func open(_ display: SCDisplay, completion: @escaping (Bool) -> Void) {
    let configuration = SCStreamConfiguration()
    configuration.capturesAudio = true
    // Translations read aloud must not become captions.
    configuration.excludesCurrentProcessAudio = true
    configuration.sampleRate = Self.sampleRate
    configuration.channelCount = 1
    // The picture is not used, so it is as small and rare as possible.
    configuration.width = 2
    configuration.height = 2
    configuration.minimumFrameInterval = CMTime(value: 1, timescale: 1)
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
    guard type == .audio, sample.isValid else { return }
    try? sample.withAudioBufferList { buffers, _ in
      guard let buffer = buffers.first, let data = buffer.mData else { return }
      let count = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
      append(UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self), count: count))
    }
  }

  func stream(_ stream: SCStream, didStopWithError error: Error) {
    lock.withLock { lost = true }
  }
}
