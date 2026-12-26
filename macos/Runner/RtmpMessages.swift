import Foundation

/// A value of AMF0, the format of RTMP commands.
enum AmfValue: Equatable {
  case number(Double)
  case bool(Bool)
  case string(String)
  case object([String: AmfValue])
  case null

  func encoded() -> Data {
    var data = Data()
    switch self {
    case .number(let value):
      data.append(0)
      data.appendBigEndian(value.bitPattern)
    case .bool(let value):
      data.append(contentsOf: [1, value ? 1 : 0])
    case .string(let value):
      data.append(2)
      data.append(Self.name(value))
    case .object(let values):
      data.append(3)
      for (key, value) in values.sorted(by: { $0.key < $1.key }) {
        data.append(Self.name(key))
        data.append(value.encoded())
      }
      data.append(contentsOf: [0, 0, 9])
    case .null:
      data.append(5)
    }
    return data
  }

  static func encode(_ values: [AmfValue]) -> Data {
    values.reduce(into: Data()) { $0.append($1.encoded()) }
  }

  /// Reads values until the end or the first one that is not understood.
  static func decode(_ data: Data) -> [AmfValue] {
    var reader = ByteReader(data)
    var values: [AmfValue] = []
    while let value = read(&reader, depth: 0) { values.append(value) }
    return values
  }

  private static func name(_ text: String) -> Data {
    let bytes = Data(text.utf8.prefix(Int(UInt16.max)))
    var data = Data()
    data.appendBigEndian(UInt16(bytes.count))
    data.append(bytes)
    return data
  }

  private static func read(_ reader: inout ByteReader, depth: Int) -> AmfValue? {
    guard depth < 16, let type = reader.byte() else { return nil }
    switch type {
    case 0:
      return reader.integer(8).map { .number(Double(bitPattern: $0)) }
    case 1:
      return reader.byte().map { .bool($0 != 0) }
    case 2:
      return reader.text().map(AmfValue.string)
    case 3, 8:
      if type == 8 && reader.integer(4) == nil { return nil }
      var values: [String: AmfValue] = [:]
      while let key = reader.text() {
        if key.isEmpty { return reader.byte() == 9 ? .object(values) : nil }
        guard let value = read(&reader, depth: depth + 1) else { return nil }
        values[key] = value
      }
      return nil
    case 5, 6:
      return .null
    default:
      return nil
    }
  }
}

struct RtmpMessage: Equatable {
  enum Kind {
    static let chunkSize: UInt8 = 1
    static let acknowledgement: UInt8 = 3
    static let userControl: UInt8 = 4
    static let windowSize: UInt8 = 5
    static let peerBandwidth: UInt8 = 6
    static let audio: UInt8 = 8
    static let video: UInt8 = 9
    static let metadata: UInt8 = 18
    static let command: UInt8 = 20
  }

  var type: UInt8
  /// Milliseconds.
  var timestamp: UInt32 = 0
  var streamId: UInt32 = 0
  var payload: Data

  static let chunkSize = 4096
  private static let extendedTimestamp: UInt32 = 0xFFFFFF

  /// Splits the message into chunks of at most `chunkSize` bytes.
  func chunks(channel: UInt8, chunkSize: Int = RtmpMessage.chunkSize) -> Data {
    let extended = timestamp >= Self.extendedTimestamp
    var data = Data(capacity: payload.count + 32)
    data.append(channel)
    data.appendBigEndian(min(timestamp, Self.extendedTimestamp), bytes: 3)
    data.appendBigEndian(UInt32(payload.count), bytes: 3)
    data.append(type)
    // The only little-endian number of the protocol.
    data.append(contentsOf: withUnsafeBytes(of: streamId.littleEndian, Array.init))
    if extended { data.appendBigEndian(timestamp) }
    var rest = payload[...]
    while true {
      data.append(rest.prefix(chunkSize))
      rest = rest.dropFirst(chunkSize)
      if rest.isEmpty { return data }
      data.append(0xC0 | channel)
      if extended { data.appendBigEndian(timestamp) }
    }
  }
}

/// Puts the chunks of an RTMP connection together to messages.
struct RtmpChunkReader {
  struct InvalidData: Error {}

  private struct Channel {
    var message = RtmpMessage(type: 0, payload: Data())
    var length = 0
    var delta: UInt32 = 0
    var extended = false
  }

  /// Servers only send short messages. The length comes from outside.
  static let maxMessage = 4 << 20
  private var chunkSize = 128
  private var channels: [Int: Channel] = [:]
  private var buffer = Data()

  /// Adds received bytes and returns the messages that are complete now.
  mutating func read(_ data: Data) throws -> [RtmpMessage] {
    buffer.append(data)
    var messages: [RtmpMessage] = []
    var reader = ByteReader(buffer)
    var used = 0
    while let message = try readChunk(&reader) {
      used = reader.position
      guard let message else { continue }
      if message.type == RtmpMessage.Kind.chunkSize {
        var payload = ByteReader(message.payload)
        guard let size = payload.integer(4), (1...UInt64(Self.maxMessage)).contains(size) else {
          throw InvalidData()
        }
        chunkSize = Int(size)
      }
      messages.append(message)
    }
    buffer = Data(buffer.dropFirst(used))
    return messages
  }

  /// Returns nil without a whole chunk, and .some(nil) for a chunk that does not
  /// complete its message.
  private mutating func readChunk(_ reader: inout ByteReader) throws -> RtmpMessage?? {
    guard let first = reader.byte() else { return nil }
    var id = Int(first & 0x3F)
    if id == 0 {
      guard let byte = reader.byte() else { return nil }
      id = 64 + Int(byte)
    } else if id == 1 {
      guard let low = reader.byte(), let high = reader.byte() else { return nil }
      id = 64 + Int(low) + Int(high) << 8
    }
    var channel = channels[id] ?? Channel()
    let format = first >> 6
    let starts = channel.message.payload.isEmpty
    guard format == 3 || starts else { throw InvalidData() }
    var time = channel.delta
    if format < 3 {
      guard let value = reader.integer(3) else { return nil }
      time = UInt32(value)
      channel.extended = time == 0xFFFFFF
      if format < 2 {
        guard let length = reader.integer(3), let type = reader.byte() else { return nil }
        guard length <= Self.maxMessage else { throw InvalidData() }
        channel.length = Int(length)
        channel.message.type = type
      }
      if format == 0 {
        guard let bytes = reader.data(4) else { return nil }
        channel.message.streamId = bytes.reversed().reduce(0) { $0 << 8 | UInt32($1) }
      }
    }
    if channel.extended {
      guard let value = reader.integer(4) else { return nil }
      time = UInt32(value)
    }
    if starts {
      if format == 0 {
        channel.message.timestamp = time
        channel.delta = 0
      } else {
        channel.message.timestamp &+= time
        channel.delta = time
      }
    }
    let left = channel.length - channel.message.payload.count
    guard let part = reader.data(min(left, chunkSize)) else { return nil }
    channel.message.payload.append(part)
    guard channel.message.payload.count == channel.length else {
      channels[id] = channel
      return .some(nil)
    }
    let message = channel.message
    channel.message.payload = Data()
    channels[id] = channel
    return message
  }
}

struct ByteReader {
  private let data: Data
  private(set) var position = 0

  init(_ data: Data) { self.data = data }

  mutating func byte() -> UInt8? { data(1)?.first }

  /// A big-endian number.
  mutating func integer(_ bytes: Int) -> UInt64? {
    data(bytes)?.reduce(0) { $0 << 8 | UInt64($1) }
  }

  mutating func data(_ count: Int) -> Data? {
    guard data.count - position >= count else { return nil }
    let start = data.startIndex + position
    position += count
    return data[start..<start + count]
  }

  /// A text after its length.
  mutating func text() -> String? {
    guard let length = integer(2), let bytes = data(Int(length)) else { return nil }
    return String(decoding: bytes, as: UTF8.self)
  }
}

extension Data {
  mutating func appendBigEndian<T: FixedWidthInteger>(
    _ value: T, bytes: Int = MemoryLayout<T>.size
  ) {
    Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0.suffix(bytes)) }
  }
}
