import XCTest

@testable import albino_client

final class RtmpTests: XCTestCase {
  func testReadsAddresses() {
    let youtube = RtmpAddress("rtmp://a.rtmp.youtube.com/live2/")
    XCTAssertEqual(youtube?.host, "a.rtmp.youtube.com")
    XCTAssertEqual(youtube?.port, 1935)
    XCTAssertEqual(youtube?.app, "live2")
    XCTAssertEqual(youtube?.url, "rtmp://a.rtmp.youtube.com/live2")
    let secure = RtmpAddress("rtmps://example.com/app/part?x=1")
    XCTAssertEqual(secure?.port, 443)
    XCTAssertEqual(secure?.isSecure, true)
    XCTAssertEqual(secure?.app, "app/part?x=1")
    XCTAssertEqual(RtmpAddress("rtmp://example.com:19350/app")?.port, 19350)
    for text in ["", "http://example.com/app", "rtmp://", "rtmp:///app", "rtmp://a:99999/app"] {
      XCTAssertNil(RtmpAddress(text), text)
    }
  }

  func testEncodesCommandValues() {
    // Examples written by hand from the AMF0 specification.
    XCTAssertEqual(AmfValue.number(1).encoded(), Data([0, 0x3F, 0xF0, 0, 0, 0, 0, 0, 0]))
    XCTAssertEqual(AmfValue.bool(true).encoded(), Data([1, 1]))
    XCTAssertEqual(AmfValue.string("ab").encoded(), Data([2, 0, 2, 0x61, 0x62]))
    XCTAssertEqual(
      AmfValue.object(["a": .null]).encoded(), Data([3, 0, 1, 0x61, 5, 0, 0, 9]))
    let values: [AmfValue] = [
      .string("한글"), .object(["b": .object(["c": .bool(false)]), "d": .number(-2.5)]), .null,
    ]
    XCTAssertEqual(AmfValue.decode(AmfValue.encode(values)), values)
    XCTAssertEqual(AmfValue.decode(Data([2, 0, 9, 0x61])), [])
  }

  func testSplitsMessagesIntoChunks() {
    let payload = Data((0..<300).map { UInt8($0 & 0xFF) })
    let message = RtmpMessage(type: 9, timestamp: 1000, streamId: 1, payload: payload)
    // The header and the split of the example in the RTMP specification.
    var expected = Data([4, 0, 0x03, 0xE8, 0, 0x01, 0x2C, 9, 1, 0, 0, 0])
    expected.append(payload[0..<128])
    expected.append(0xC4)
    expected.append(payload[128..<256])
    expected.append(0xC4)
    expected.append(payload[256...])
    XCTAssertEqual(message.chunks(channel: 4, chunkSize: 128), expected)
  }

  func testReadsChunksInAnyPieces() throws {
    let messages = [
      RtmpMessage(type: 9, timestamp: 0x1000001, streamId: 1, payload: Data(count: 300)),
      RtmpMessage(type: 8, timestamp: 5, streamId: 1, payload: Data([1, 2, 3])),
    ]
    let bytes = messages.reduce(Data()) { $0 + $1.chunks(channel: 6, chunkSize: 128) }
    var reader = RtmpChunkReader()
    var read: [RtmpMessage] = []
    for byte in bytes { read += try reader.read(Data([byte])) }
    XCTAssertEqual(read, messages)

    // Short headers take the rest from the message before.
    var short = RtmpChunkReader()
    let next = Data([0x43, 0, 0, 10, 0, 0, 1, 8, 7, 0x83, 0, 0, 10, 6, 0xC3, 5])
    let first = RtmpMessage(type: 8, timestamp: 100, streamId: 1, payload: Data([9]))
    let all = try short.read(first.chunks(channel: 3) + next)
    XCTAssertEqual(all.map(\.timestamp), [100, 110, 120, 130])
    XCTAssertEqual(all.map(\.payload), [Data([9]), Data([7]), Data([6]), Data([5])])
    XCTAssertEqual(all.map(\.streamId), [1, 1, 1, 1])
  }

  func testRefusesHugeMessages() {
    var reader = RtmpChunkReader()
    XCTAssertThrowsError(try reader.read(Data([3, 0, 0, 0, 0xFF, 0xFF, 0xFF, 8, 0, 0, 0, 0])))
    var other = RtmpChunkReader()
    XCTAssertThrowsError(
      try other.read(
        RtmpMessage(type: 1, payload: Data(count: 4)).chunks(channel: 2)))
  }
}
