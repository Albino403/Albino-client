import AVFoundation
import VideoToolbox

enum StreamAudioFormat {
  static let sampleRate: Double = 48000
  static let channels = 2
  static let bitrate = 160_000
  /// Samples per channel in one AAC packet.
  static let packetSize = 1024
  /// AAC-LC with 48 kHz and two channels, as players expect it before the sound.
  static let decoderSettings = Data([0x11, 0x90])
}

/// Encodes H.264 on the graphics card.
final class StreamVideoEncoder {
  /// YouTube asks for at most 4 seconds.
  private static let keyFrameSeconds = 2

  private let session: VTCompressionSession
  private let format: StreamVideoFormat
  private let sink: (StreamPacket) -> Void
  private let lock = NSLock()
  private var failed = false

  /// `sink` is called on a thread of the encoder.
  init(
    _ format: StreamVideoFormat, requiresHardware: Bool = true,
    sink: @escaping (StreamPacket) -> Void
  ) throws {
    self.format = format
    self.sink = sink
    let specification =
      [kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: requiresHardware]
      as CFDictionary
    var created: VTCompressionSession?
    let status = VTCompressionSessionCreate(
      allocator: nil, width: Int32(format.width), height: Int32(format.height),
      codecType: kCMVideoCodecType_H264, encoderSpecification: specification,
      imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil,
      refcon: nil, compressionSessionOut: &created)
    guard status == noErr, let created else { throw StreamError(code: "stream_no_encoder") }
    session = created
    let bitrate = format.bitrateKbps * 1000
    let properties: [CFString: Any] = [
      kVTCompressionPropertyKey_RealTime: true,
      kVTCompressionPropertyKey_AllowFrameReordering: false,
      kVTCompressionPropertyKey_ProfileLevel: kVTProfileLevel_H264_High_AutoLevel,
      kVTCompressionPropertyKey_AverageBitRate: bitrate,
      // Bytes within two seconds.
      kVTCompressionPropertyKey_DataRateLimits: [bitrate / 8 * 2, 2],
      kVTCompressionPropertyKey_ExpectedFrameRate: format.fps,
      kVTCompressionPropertyKey_MaxKeyFrameInterval: format.fps * Self.keyFrameSeconds,
      kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration: Self.keyFrameSeconds,
      kVTCompressionPropertyKey_ColorPrimaries: kCVImageBufferColorPrimaries_ITU_R_709_2,
      kVTCompressionPropertyKey_TransferFunction: kCVImageBufferTransferFunction_ITU_R_709_2,
      kVTCompressionPropertyKey_YCbCrMatrix: kCVImageBufferYCbCrMatrix_ITU_R_709_2,
    ]
    // Not every encoder knows every property, and the defaults also work.
    for (key, value) in properties {
      VTSessionSetProperty(session, key: key, value: value as CFTypeRef)
    }
    guard VTCompressionSessionPrepareToEncodeFrames(session) == noErr else {
      throw StreamError(code: "stream_no_encoder")
    }
  }

  deinit { VTCompressionSessionInvalidate(session) }

  /// `index` counts pictures at the configured rate.
  func encode(_ picture: CVPixelBuffer, index: Int64, keyFrame: Bool) throws {
    let options = [kVTEncodeFrameOptionKey_ForceKeyFrame: keyFrame] as CFDictionary
    let time = CMTime(value: index, timescale: CMTimeScale(format.fps))
    let status = VTCompressionSessionEncodeFrame(
      session, imageBuffer: picture, presentationTimeStamp: time,
      duration: CMTime(value: 1, timescale: CMTimeScale(format.fps)), frameProperties: options,
      infoFlagsOut: nil
    ) { [weak self] status, _, sample in
      guard let self else { return }
      guard status == noErr else { return self.lock.withLock { self.failed = true } }
      if let sample, let packet = Self.packet(sample) { self.sink(packet) }
    }
    guard status == noErr, !lock.withLock({ failed }) else {
      throw StreamError(code: "stream_encoder_failed")
    }
  }

  /// Waits until everything was given to the sink.
  func finish() { VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid) }

  private static func packet(_ sample: CMSampleBuffer) -> StreamPacket? {
    guard let block = sample.dataBuffer, let data = try? block.dataBytes() else { return nil }
    let attachments =
      CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
      as? [[CFString: Any]]
    let isKeyFrame = attachments?.first?[kCMSampleAttachmentKey_NotSync] as? Bool != true
    var settings: Data?
    if isKeyFrame {
      let atoms =
        sample.formatDescription.flatMap {
          CMFormatDescriptionGetExtension(
            $0, extensionKey: kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms)
        } as? [String: Any]
      settings = atoms?["avcC"] as? Data
      if settings == nil { return nil }
    }
    return StreamPacket(
      kind: .video, time: sample.presentationTimeStamp.seconds, data: data, keyFrame: settings)
  }
}

/// Encodes stereo sound as AAC.
final class StreamAudioEncoder {
  /// Samples that the encoder puts before the sound.
  private static let delay = 2112

  private let converter: AVAudioConverter
  private let input: AVAudioPCMBuffer
  private let output: AVAudioCompressedBuffer
  private let sink: (StreamPacket) -> Void
  private var firstPosition: Int64?
  private var packets: Int64 = 0

  init(sink: @escaping (StreamPacket) -> Void) throws {
    self.sink = sink
    var description = AudioStreamBasicDescription(
      mSampleRate: StreamAudioFormat.sampleRate, mFormatID: kAudioFormatMPEG4AAC,
      mFormatFlags: 0, mBytesPerPacket: 0,
      mFramesPerPacket: UInt32(StreamAudioFormat.packetSize), mBytesPerFrame: 0,
      mChannelsPerFrame: UInt32(StreamAudioFormat.channels), mBitsPerChannel: 0, mReserved: 0)
    guard
      let from = AVAudioFormat(
        standardFormatWithSampleRate: StreamAudioFormat.sampleRate,
        channels: AVAudioChannelCount(StreamAudioFormat.channels)),
      let to = AVAudioFormat(streamDescription: &description),
      let converter = AVAudioConverter(from: from, to: to),
      let input = AVAudioPCMBuffer(
        pcmFormat: from, frameCapacity: AVAudioFrameCount(StreamAudioFormat.packetSize))
    else { throw StreamError(code: "stream_no_encoder") }
    converter.bitRate = StreamAudioFormat.bitrate
    self.converter = converter
    self.input = input
    output = AVAudioCompressedBuffer(
      format: to, packetCapacity: 4,
      maximumPacketSize: max(converter.maximumOutputPacketSize, 2048))
  }

  /// `samples` holds `packetSize` interleaved stereo samples that directly follow
  /// the ones before. `position` counts samples since the start of the broadcast.
  func encode(_ samples: [Float], position: Int64) throws {
    if firstPosition == nil { firstPosition = position }
    input.frameLength = input.frameCapacity
    for channel in 0..<StreamAudioFormat.channels {
      guard let plane = input.floatChannelData?[channel] else { continue }
      for i in 0..<StreamAudioFormat.packetSize {
        plane[i] = samples[i * StreamAudioFormat.channels + channel]
      }
    }
    var given = false
    while true {
      output.packetCount = 0
      output.byteLength = 0
      var problem: NSError?
      let status = converter.convert(to: output, error: &problem) { [input] _, state in
        state.pointee = given ? .noDataNow : .haveData
        defer { given = true }
        return given ? nil : input
      }
      guard status != .error else { throw StreamError(code: "stream_encoder_failed") }
      for i in 0..<Int(output.packetCount) {
        guard let place = output.packetDescriptions?[i] else { continue }
        let start = firstPosition! + packets * Int64(StreamAudioFormat.packetSize)
        packets += 1
        sink(
          StreamPacket(
            kind: .audio,
            time: Double(start - Int64(Self.delay)) / StreamAudioFormat.sampleRate,
            data: Data(
              bytes: output.data + Int(place.mStartOffset), count: Int(place.mDataByteSize))))
      }
      if status != .haveData || output.packetCount == 0 { return }
    }
  }
}
