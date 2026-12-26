import AVFoundation
import CoreMedia

enum StreamClock {
  /// Seconds of the clock that also stamps recorded sound.
  static var now: Double { CMClockGetTime(CMClockGetHostTimeClock()).seconds }
}

/// Recorded stereo sound on a timeline of samples since the start of a broadcast.
/// Gaps in the recording are silent.
final class StreamAudioTrack {
  private static let rate = StreamAudioFormat.sampleRate
  private static let channels = StreamAudioFormat.channels
  /// Times of recorded sound jitter. Only a larger difference moves the timeline.
  private static let tolerance = Int64(rate / 25)
  private static let maxBuffered = Int64(rate * 2)

  private let origin: Double
  private let lock = NSLock()
  // Guarded by `lock`.
  private var isRecording = false
  /// Position of the first sample in `samples`.
  private var start: Int64 = 0
  private var samples: [Float] = []

  /// `origin` is the time of the first sample.
  init(origin: Double) { self.origin = origin }

  /// Whether a device is being recorded now.
  var isAvailable: Bool {
    get { lock.withLock { isRecording } }
    set { lock.withLock { isRecording = newValue } }
  }

  func append(_ sample: CMSampleBuffer, time: CMTime) {
    let sound = try? sample.withAudioBufferList { buffers, _ in Self.stereo(buffers) }
    if let sound, time.isNumeric { append(sound, time: time.seconds) }
  }

  /// Adds interleaved stereo samples that were recorded at `time`.
  func append(_ sound: [Float], time: Double) {
    let position = Int64(((time - origin) * Self.rate).rounded())
    lock.withLock {
      let end = start + Int64(samples.count / Self.channels)
      var skipped = 0
      if position > end + Self.tolerance {
        if position - end > Self.maxBuffered {
          samples = []
          start = position
        } else {
          samples.append(
            contentsOf: repeatElement(0, count: Int(position - end) * Self.channels))
        }
      } else if position < end - Self.tolerance {
        skipped = Int(min(end - position, Int64(sound.count / Self.channels)))
      }
      samples.append(contentsOf: sound.dropFirst(skipped * Self.channels))
      let excess = samples.count / Self.channels - Int(Self.maxBuffered)
      if excess > 0 {
        samples.removeFirst(excess * Self.channels)
        start += Int64(excess)
      }
    }
  }

  /// Adds the sound from `position` to interleaved stereo `mix` and forgets
  /// everything before its end.
  func mix(into mix: inout [Float], position: Int64) {
    let end = position + Int64(mix.count / Self.channels)
    lock.withLock {
      let buffered = start + Int64(samples.count / Self.channels)
      let first = max(position, start)
      let last = min(end, buffered)
      if first < last {
        let from = Int(first - start) * Self.channels
        let to = Int(first - position) * Self.channels
        for i in 0..<Int(last - first) * Self.channels { mix[to + i] += samples[from + i] }
      }
      let used = min(max(end - start, 0), buffered - start)
      samples.removeFirst(Int(used) * Self.channels)
      start = max(end, start + used)
    }
  }

  /// Reads samples with one buffer per channel or all channels in one buffer.
  private static func stereo(_ buffers: UnsafeMutableAudioBufferListPointer) -> [Float] {
    guard let first = buffers.first, let left = first.mData, first.mNumberChannels > 0 else {
      return []
    }
    let step = Int(first.mNumberChannels)
    let count = Int(first.mDataByteSize) / MemoryLayout<Float>.size / step
    let leftSamples = left.assumingMemoryBound(to: Float.self)
    var rightSamples = step > 1 ? leftSamples + 1 : leftSamples
    if step == 1, buffers.count > 1, let right = buffers[1].mData,
      buffers[1].mDataByteSize >= first.mDataByteSize
    {
      rightSamples = right.assumingMemoryBound(to: Float.self)
    }
    var sound = [Float](repeating: 0, count: count * 2)
    for i in 0..<count {
      sound[i * 2] = leftSamples[i * step]
      sound[i * 2 + 1] = rightSamples[i * step]
    }
    return sound
  }
}

/// A device whose sound goes onto a track. Used on the main thread.
protocol StreamSoundSource: AnyObject {
  /// Called about once a second. Opens the device when it is not recorded.
  func check()
  func stop()
}

/// Everything that the computer plays.
final class StreamSystemSound: StreamSoundSource {
  private let track: StreamAudioTrack
  private var recorder: SoundRecorder?
  private var isOpening = false
  private var isStopped = false

  init(track: StreamAudioTrack) { self.track = track }

  func check() {
    if let recorder, recorder.isLost {
      recorder.stop()
      self.recorder = nil
      track.isAvailable = false
    }
    guard recorder == nil, !isOpening, !isStopped else { return }
    isOpening = true
    let recorder = SoundRecorder(
      sampleRate: Int(StreamAudioFormat.sampleRate), channels: StreamAudioFormat.channels,
      excludesOwnSound: false
    ) { [track] in track.append($0, time: $0.presentationTimeStamp) }
    recorder.start { [weak self] started in
      guard let self, started, !self.isStopped else {
        recorder.stop()
        self?.isOpening = false
        return
      }
      self.isOpening = false
      self.recorder = recorder
      self.track.isAvailable = true
    }
  }

  func stop() {
    isStopped = true
    recorder?.stop()
    recorder = nil
    track.isAvailable = false
  }
}

/// The default microphone, also after it was changed.
final class StreamMicrophone: NSObject, StreamSoundSource, AVCaptureAudioDataOutputSampleBufferDelegate {
  private let track: StreamAudioTrack
  // Starting and stopping a device blocks.
  private let queue = DispatchQueue(label: "albino.stream.microphone", qos: .userInitiated)
  private let sampleQueue = DispatchQueue(label: "albino.stream.microphone.samples")
  private var hasAsked = false
  // Used only on `queue`.
  private var session: AVCaptureSession?
  private var deviceId: String?
  private var isStopped = false

  init(track: StreamAudioTrack) { self.track = track }

  func check() {
    switch AVCaptureDevice.authorizationStatus(for: .audio) {
    case .authorized:
      queue.async { self.follow(AVCaptureDevice.default(for: .audio)) }
    case .notDetermined where !hasAsked:
      hasAsked = true
      AVCaptureDevice.requestAccess(for: .audio) { _ in }
    default:
      // The broadcast goes on without the voice, which its status shows.
      break
    }
  }

  func stop() {
    queue.async {
      self.isStopped = true
      self.close()
    }
  }

  private func follow(_ device: AVCaptureDevice?) {
    guard !isStopped else { return }
    if let session, session.isRunning, device?.uniqueID == deviceId { return }
    close()
    guard let device, let input = try? AVCaptureDeviceInput(device: device) else { return }
    let session = AVCaptureSession()
    let output = AVCaptureAudioDataOutput()
    output.audioSettings = [
      AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: StreamAudioFormat.sampleRate,
      AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
      AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
    ]
    output.setSampleBufferDelegate(self, queue: sampleQueue)
    guard session.canAddInput(input), session.canAddOutput(output) else { return }
    session.addInput(input)
    session.addOutput(output)
    session.startRunning()
    self.session = session
    deviceId = device.uniqueID
    track.isAvailable = session.isRunning
  }

  private func close() {
    session?.stopRunning()
    session = nil
    track.isAvailable = false
  }

  func captureOutput(
    _ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection
  ) {
    var time = sample.presentationTimeStamp
    if let clock = connection.inputPorts.first?.clock {
      time = CMSyncConvertTime(time, from: clock, to: CMClockGetHostTimeClock())
    }
    track.append(sample, time: time)
  }
}
