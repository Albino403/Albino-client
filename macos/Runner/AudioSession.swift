import CoreMedia
import Foundation

/// Records what other programs play as 16 kHz mono PCM, in memory only.
final class AudioSession {
  private static let sampleRate = 16000
  private static let bytesPerSample = 2
  /// Long enough to survive a slow UI frame between two reads. It also keeps one
  /// read below the server's limit of 64000 bytes.
  private static let maxBytes = sampleRate * bytesPerSample
  private static let maxSilence: TimeInterval = 1

  // Translations read aloud must not become captions.
  private lazy var recorder = SoundRecorder(
    sampleRate: Self.sampleRate, channels: 1, excludesOwnSound: true
  ) { [weak self] in self?.append($0) }
  private var lastRead = ProcessInfo.processInfo.systemUptime

  private let lock = NSLock()
  // Guarded by `lock`.
  private var pcm = Data()

  /// Whether macOS ended the recording.
  var isLost: Bool { recorder.isLost }

  /// Calls `completion` on the main thread with whether the recording runs.
  func start(completion: @escaping (Bool) -> Void) { recorder.start(completion: completion) }

  func stop() { recorder.stop() }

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

  private func append(_ sample: CMSampleBuffer) {
    try? sample.withAudioBufferList { buffers, _ in
      guard let buffer = buffers.first, let data = buffer.mData else { return }
      let count = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
      append(UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self), count: count))
    }
  }
}
