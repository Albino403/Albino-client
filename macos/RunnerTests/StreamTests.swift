import AVFoundation
import FlutterMacOS
import VideoToolbox
import XCTest

@testable import albino_client

final class StreamTests: HandlerTestCase {
  private let format = StreamVideoFormat(width: 640, height: 360, fps: 30, bitrateKbps: 2000)
  private let fast = StreamOutput.Timing(
    timeout: 2, retryDelay: 0.05, liveAfter: 0.3, confirmedAfter: 0.6)

  private func wait(
    _ seconds: Double = 10, line: UInt = #line, until condition: () -> Bool
  ) {
    let deadline = Date().addingTimeInterval(seconds)
    while !condition() {
      guard Date() < deadline else { return XCTFail("Timed out.", line: line) }
      RunLoop.main.run(until: Date().addingTimeInterval(0.01))
    }
  }

  private func stop(_ pipeline: StreamPipeline) {
    let stopped = expectation(description: "stopped")
    pipeline.stop { stopped.fulfill() }
    wait(for: [stopped], timeout: 3)
  }

  /// A picture with one color per half: red on the left and blue on the right.
  private func picture(width: Int, height: Int) -> CVPixelBuffer {
    var buffer: CVPixelBuffer?
    let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary
    CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, attributes, &buffer)
    CVPixelBufferLockBaseAddress(buffer!, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer!, []) }
    let base = CVPixelBufferGetBaseAddress(buffer!)!.assumingMemoryBound(to: UInt8.self)
    let stride = CVPixelBufferGetBytesPerRow(buffer!)
    for y in 0..<height {
      for x in 0..<width {
        let pixel = base + y * stride + x * 4
        pixel[0] = x < width / 2 ? 0 : 200
        pixel[1] = 0
        pixel[2] = x < width / 2 ? 200 : 0
        pixel[3] = 255
      }
    }
    return buffer!
  }

  /// Blue, green, red.
  private func color(_ buffer: CVPixelBuffer, x: Int, y: Int) -> [Int] {
    CVPixelBufferLockBaseAddress(buffer, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
    let pixel = base + y * CVPixelBufferGetBytesPerRow(buffer) + x * 4
    return (0..<3).map { Int(pixel[$0]) }
  }

  private func assertColor(
    _ actual: [Int], _ expected: [Int], within tolerance: Int = 3, line: UInt = #line
  ) {
    XCTAssert(
      zip(actual, expected).allSatisfy { abs($0 - $1) <= tolerance },
      "\(actual) is not \(expected)", line: line)
  }

  // MARK: Picture

  func testFitsPicturesAndCaptions() throws {
    let compositor = try StreamCompositor(width: 640, height: 360)
    assertColor(color(try compositor.compose(nil), x: 320, y: 180), [0, 0, 0])

    // A square leaves 140 black pixels on both sides.
    let square = picture(width: 200, height: 200)
    var composed = try compositor.compose(square)
    assertColor(color(composed, x: 130, y: 180), [0, 0, 0])
    assertColor(color(composed, x: 145, y: 5), [0, 0, 200])
    assertColor(color(composed, x: 495, y: 355), [200, 0, 0])

    // A caption near the top left covers its place and nothing else.
    compositor.setCaptions(
      StreamCaptions(
        frameSize: CGSize(width: 200, height: 200),
        items: [StreamCaption(text: "가", box: CGRect(x: 10, y: 10, width: 80, height: 40))]))
    composed = try compositor.compose(square)
    // 92 % of 0x181C24 above the red.
    assertColor(color(composed, x: 160, y: 20), [33, 26, 38])
    assertColor(color(composed, x: 160, y: 340), [0, 0, 200])
    var bright = 0
    for y in 20..<85 {
      for x in 160..<300 where color(composed, x: x, y: y).min()! > 200 { bright += 1 }
    }
    XCTAssertGreaterThan(bright, 50)

    compositor.setCaptions(StreamCaptions(frameSize: CGSize(width: 1, height: 1), items: []))
    assertColor(color(try compositor.compose(square), x: 160, y: 20), [0, 0, 200])

    let preview = try XCTUnwrap(compositor.preview(of: composed))
    XCTAssertEqual(NSBitmapImageRep(data: preview)?.pixelsWide, 640)
  }

  // MARK: Sound

  func testKeepsSoundOnItsTime() {
    let track = StreamAudioTrack(origin: 100)
    func mix(_ position: Int64, _ count: Int) -> [Float] {
      var mix = [Float](repeating: 0, count: count * 2)
      track.mix(into: &mix, position: position)
      return mix
    }
    let loud = [Float](repeating: 0.5, count: 9600)
    track.append(loud, time: 100.1)
    XCTAssertEqual(mix(4798, 4), [0, 0, 0, 0, 0.5, 0.5, 0.5, 0.5])
    // A small jitter does not leave a gap.
    track.append(loud, time: 100.21)
    XCTAssertEqual(mix(9598, 4), [Float](repeating: 0.5, count: 8))
    // The same sound again is skipped, and a pause is silent.
    track.append(loud, time: 100.2)
    track.append(loud, time: 100.4)
    XCTAssertEqual(mix(14398, 4), [0.5, 0.5, 0.5, 0.5, 0, 0, 0, 0])
    XCTAssertEqual(mix(19199, 2), [0, 0, 0.5, 0.5])
    // Nothing is left for a position in the past.
    XCTAssertEqual(mix(100, 1), [0, 0])
    // Sound that nobody reads does not grow without end.
    for i in 0..<50 { track.append(loud, time: 101 + Double(i) / 10) }
    XCTAssertEqual(mix(Int64(3 * 48000), 1), [0, 0])
    XCTAssertEqual(mix(Int64(5.9 * 48000), 1), [0.5, 0.5])
  }

  // MARK: Broadcast

  func testBroadcastsPictureAndSound() throws {
    let server = try RtmpTestServer()
    defer { server.stop() }
    let origin = StreamClock.now
    let track = StreamAudioTrack(origin: origin)
    // A tone of 1000 Hz that is recorded in pieces of 100 ms.
    let tone = (0..<4800).flatMap { i -> [Float] in
      let value = Float(sin(Double(i) * 2 * .pi * 1000 / 48000)) * 0.5
      return [value, value]
    }
    var recorded = 0
    let recording = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { _ in
      while origin + Double(recorded + 1) / 10 < StreamClock.now {
        track.append(tone, time: origin + Double(recorded) / 10)
        recorded += 1
      }
    }
    defer { recording.invalidate() }
    let frame = CaptureSession.Frame(id: 1, buffer: picture(width: 1280, height: 720))
    let pipeline = StreamPipeline(
      format: format,
      output: StreamOutput(
        address: server.address, key: "test-key", format: format, timing: fast),
      origin: origin, tracks: [track], requiresHardware: false
    ) { frame }
    XCTAssertNil(pipeline.takePreview())
    pipeline.start()
    XCTAssertEqual(pipeline.status.state, .connecting)
    wait { pipeline.status.state == .live && pipeline.status.fps > 0 }
    wait { server.messages(RtmpMessage.Kind.video).count > 90 }
    XCTAssertNotNil(pipeline.takePreview())
    let status = pipeline.status
    XCTAssertNil(status.error)
    XCTAssertEqual(status.fps, 30, accuracy: 5)
    XCTAssertEqual(status.reconnects, 0)
    XCTAssertEqual(server.connections, 1)
    stop(pipeline)
    wait { server.commands.contains { $0.first == .string("deleteStream") } }

    let commands = server.commands
    XCTAssertEqual(
      commands.compactMap(\.first),
      ["connect", "releaseStream", "FCPublish", "createStream", "publish", "FCUnpublish", "deleteStream"]
        .map(AmfValue.string))
    guard case .object(let app) = commands[0][2] else { return XCTFail("No connect object.") }
    XCTAssertEqual(app["app"], .string("live2"))
    XCTAssertEqual(app["tcUrl"], .string(server.address.url))
    XCTAssertEqual(commands[4][2...], [.null, .string("test-key"), .string("live")])
    XCTAssertTrue(
      server.messages(RtmpMessage.Kind.userControl).contains {
        $0.payload == Data([0, 7, 1, 2, 3, 4])
      })
    guard case .object(let info)? = AmfValue.decode(
      try XCTUnwrap(server.messages(RtmpMessage.Kind.metadata).first).payload).last
    else { return XCTFail("No metadata.") }
    XCTAssertEqual(info["width"], .number(640))

    let media = server.messages.filter {
      $0.type == RtmpMessage.Kind.audio || $0.type == RtmpMessage.Kind.video
    }
    XCTAssertEqual(media.map(\.timestamp), media.map(\.timestamp).sorted())
    XCTAssertEqual(media.first?.timestamp, 0)
    let video = server.messages(RtmpMessage.Kind.video)
    XCTAssertEqual(video.first?.payload.prefix(5), Data([0x17, 0, 0, 0, 0]))
    XCTAssertEqual(video[1].payload.prefix(5), Data([0x17, 1, 0, 0, 0]))
    // A key frame at least every two seconds.
    let keys = video.dropFirst().filter { $0.payload.first == 0x17 }.map(\.timestamp)
    XCTAssertLessThanOrEqual(zip(keys, keys.dropFirst()).map { $1 - $0 }.max() ?? 0, 2100)

    let decoded = try decode(
      video[2].payload.first == 0x17 ? video[2] : video[1],
      settings: Data(video[0].payload.dropFirst(5)))
    XCTAssertEqual(CVPixelBufferGetWidth(decoded), 640)
    assertColor(color(decoded, x: 100, y: 180), [0, 0, 200], within: 12)
    assertColor(color(decoded, x: 540, y: 180), [200, 0, 0], within: 12)

    let audio = server.messages(RtmpMessage.Kind.audio)
    XCTAssertEqual(audio.first?.payload, Data([0xAF, 0]) + StreamAudioFormat.decoderSettings)
    let packets = audio.dropFirst()
    XCTAssertTrue(packets.allSatisfy { $0.payload.prefix(2) == Data([0xAF, 1]) })
    let sound = try decode(packets.map { Data($0.payload.dropFirst(2)) })
    XCTAssertEqual(sound.map(abs).max() ?? 0, 0.5, accuracy: 0.1)
    // 1000 Hz crosses zero upwards 1000 times a second.
    let start = try XCTUnwrap(sound.firstIndex { abs($0) > 0.4 }) + 2000
    let part = sound[start..<start + 24000]
    let crossings = zip(part, part.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count
    XCTAssertEqual(Double(crossings), 500, accuracy: 3)
  }

  func testExplainsWhyABroadcastFailed() throws {
    func failure(_ address: RtmpAddress) -> StreamStatus {
      let pipeline = StreamPipeline(
        format: format,
        output: StreamOutput(address: address, key: "k", format: format, timing: fast),
        origin: StreamClock.now, tracks: [], requiresHardware: false
      ) { nil }
      pipeline.start()
      wait { pipeline.status.state == .failed }
      let status = pipeline.status
      stop(pipeline)
      return status
    }
    let rejecting = try RtmpTestServer(.reject)
    XCTAssertEqual(failure(rejecting.address).error, "stream_rejected")
    XCTAssertEqual(rejecting.connections, 1)
    rejecting.stop()
    XCTAssertEqual(failure(rejecting.address).error, "stream_connect_failed")

    // A wrong key can look right until the first picture.
    let hangingUp = try RtmpTestServer(.hangUp)
    let status = failure(hangingUp.address)
    XCTAssertEqual(status.error, "stream_rejected")
    XCTAssertEqual(status.reconnects, 2)
    XCTAssertEqual(hangingUp.connections, 3)
    hangingUp.stop()
  }

  func testConnectsAgain() throws {
    let server = try RtmpTestServer()
    let output = StreamOutput(address: server.address, key: "k", format: format, timing: fast)
    defer { output.stop {} }
    var time = 0.0
    func push() {
      time += 0.1
      output.push(StreamPacket(kind: .video, time: time, data: Data([1]), keyFrame: Data([2])))
      output.push(StreamPacket(kind: .audio, time: time, data: Data([3])))
    }
    output.start()
    wait { push(); return output.status.state == .live }
    // Long enough for a confirmed connection.
    let confirmed = Date().addingTimeInterval(1)
    wait { push(); return Date() > confirmed }
    server.stop()
    wait { push(); return output.status.state == .reconnecting }
    wait { push(); return output.status.state == .failed }
    XCTAssertEqual(output.status.error, "stream_network_lost")
    XCTAssertGreaterThan(output.status.reconnects, 10)
  }

  // MARK: Handler

  private let arguments: [String: Any] = [
    "kind": "window", "handle": 4_000_000_000, "width": 1280, "height": 720, "fps": 30,
    "bitrateKbps": 4500, "microphone": false, "address": "rtmp://127.0.0.1/app", "key": "secret",
  ]

  func testChecksArguments() {
    let handler = StreamHandler()
    XCTAssertNotNil(StreamHandler.settings(arguments))
    let wrong: [(String, Any)] = [
      ("kind", "file"), ("handle", 0), ("width", 1281), ("width", 4000), ("height", 100),
      ("fps", 61), ("bitrateKbps", 100), ("address", "http://x/y"), ("key", ""),
      ("microphone", "yes"),
    ]
    for (name, value) in wrong {
      let answer = call(handler, "stream.start", arguments.merging([name: value]) { $1 })
      let error = answer as? FlutterError
      XCTAssertEqual(error?.code, "invalid_stream_arguments", name)
      XCTAssertFalse(error?.message?.contains("secret") ?? true)
    }
    XCTAssertEqual(errorCode(handler, "stream.start", arguments), "capture_target_closed")
    XCTAssertEqual(errorCode(handler, "stream.status"), "stream_not_started")
    XCTAssertNil(call(handler, "stream.readPreview"))
    XCTAssertNil(call(handler, "stream.stop"))
    handler.close()
  }

  func testChecksCaptions() {
    let item: [String: Any] = ["text": "안녕", "x": 1.5, "y": -2, "width": 3, "height": 4.0]
    func captions(_ item: [String: Any], width: Any = 100) -> StreamCaptions? {
      StreamHandler.captions(["frameWidth": width, "frameHeight": 50.0, "items": [item]])
    }
    let valid = captions(item)
    XCTAssertEqual(valid?.items.first?.box, CGRect(x: 1.5, y: -2, width: 3, height: 4))
    XCTAssertNil(captions(item, width: 0))
    XCTAssertNil(captions(item.merging(["x": Double.nan]) { $1 }))
    XCTAssertNil(captions(item.merging(["width": 0]) { $1 }))
    XCTAssertNil(captions(item.merging(["text": String(repeating: "a", count: 2001)]) { $1 }))
    XCTAssertEqual(errorCode(StreamHandler(), "stream.setCaptions"), "invalid_stream_captions")
  }

  // MARK: Decoding

  private func decode(_ message: RtmpMessage, settings: Data) throws -> CVPixelBuffer {
    // The settings hold one sequence and one picture parameter set, each after its
    // length. The colors are described there too.
    var reader = ByteReader(Data(settings.dropFirst(6)))
    let sequence = try XCTUnwrap(reader.integer(2).flatMap { reader.data(Int($0)) })
    XCTAssertEqual(reader.byte(), 1)
    let picture = try XCTUnwrap(reader.integer(2).flatMap { reader.data(Int($0)) })
    var description: CMFormatDescription?
    let created = Array(sequence).withUnsafeBufferPointer { first in
      Array(picture).withUnsafeBufferPointer { second in
        CMVideoFormatDescriptionCreateFromH264ParameterSets(
          allocator: nil, parameterSetCount: 2,
          parameterSetPointers: [first.baseAddress!, second.baseAddress!],
          parameterSetSizes: [first.count, second.count], nalUnitHeaderLength: 4,
          formatDescriptionOut: &description)
      }
    }
    XCTAssertEqual(created, noErr)
    var session: VTDecompressionSession?
    VTDecompressionSessionCreate(
      allocator: nil, formatDescription: description!, decoderSpecification: nil,
      imageBufferAttributes: [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA]
        as CFDictionary, outputCallback: nil, decompressionSessionOut: &session)
    let data = Data(message.payload.dropFirst(5))
    let block = try CMBlockBuffer(length: data.count)
    try data.withUnsafeBytes { try block.replaceDataBytes(with: $0) }
    let sample = try CMSampleBuffer(
      dataBuffer: block, formatDescription: description, numSamples: 1, sampleTimings: [],
      sampleSizes: [data.count])
    var image: CVPixelBuffer?
    VTDecompressionSessionDecodeFrame(
      try XCTUnwrap(session), sampleBuffer: sample, flags: [], infoFlagsOut: nil
    ) { status, _, buffer, _, _ in
      XCTAssertEqual(status, noErr)
      image = buffer
    }
    VTDecompressionSessionWaitForAsynchronousFrames(session!)
    return try XCTUnwrap(image)
  }

  /// Decodes AAC packets to the samples of the left channel.
  private func decode(_ packets: [Data]) throws -> [Float] {
    var description = AudioStreamBasicDescription(
      mSampleRate: 48000, mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0, mBytesPerPacket: 0,
      mFramesPerPacket: 1024, mBytesPerFrame: 0, mChannelsPerFrame: 2, mBitsPerChannel: 0,
      mReserved: 0)
    let from = try XCTUnwrap(AVAudioFormat(streamDescription: &description))
    let to = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2))
    let converter = try XCTUnwrap(AVAudioConverter(from: from, to: to))
    var sound: [Float] = []
    for packet in packets {
      let input = AVAudioCompressedBuffer(
        format: from, packetCapacity: 1, maximumPacketSize: packet.count)
      packet.copyBytes(
        to: input.data.assumingMemoryBound(to: UInt8.self), count: packet.count)
      input.byteLength = UInt32(packet.count)
      input.packetCount = 1
      input.packetDescriptions?[0] = AudioStreamPacketDescription(
        mStartOffset: 0, mVariableFramesInPacket: 0, mDataByteSize: UInt32(packet.count))
      let output = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: to, frameCapacity: 4096))
      var given = false
      var problem: NSError?
      converter.convert(to: output, error: &problem) { _, state in
        state.pointee = given ? .noDataNow : .haveData
        defer { given = true }
        return given ? nil : input
      }
      XCTAssertNil(problem)
      sound += UnsafeBufferPointer(
        start: output.floatChannelData![0], count: Int(output.frameLength))
    }
    return sound
  }
}
