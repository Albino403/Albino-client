import Foundation
import Network

struct RtmpAddress: Equatable {
  let host: String
  let port: UInt16
  let isSecure: Bool
  /// Path of the server without the first slash.
  let app: String
  let url: String

  /// Nil unless `text` is an rtmp:// or rtmps:// address.
  init?(_ text: String) {
    var text = text
    while text.hasSuffix("/") { text.removeLast() }
    guard text.utf8.count < 1024, let parts = URLComponents(string: text),
      let scheme = parts.scheme?.lowercased(), scheme == "rtmp" || scheme == "rtmps",
      let host = parts.host, !host.isEmpty, let end = text.range(of: "://")?.upperBound
    else { return nil }
    self.host = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
    isSecure = scheme == "rtmps"
    guard let port = UInt16(exactly: parts.port ?? (isSecure ? 443 : 1935)), port > 0 else {
      return nil
    }
    self.port = port
    app = text[end...].firstIndex(of: "/").map { String(text[text.index(after: $0)...]) } ?? ""
    url = text
  }
}

/// One publishing connection to an RTMP(S) server. Uses only its queue.
///
/// Neither the address nor the key leaves this class, also not for logs.
final class RtmpClient {
  enum Failure: Error {
    /// The server cannot be reached.
    case unreachable
    /// The server was reached but does not accept the broadcast.
    case rejected
    /// The connection ended while publishing.
    case lost
  }

  private enum Step { case opening, handshake, connecting, creating, publishing, ready, closed }

  private enum Transaction {
    static let connect = 1.0
    static let release = 2.0
    static let prepare = 3.0
    static let create = 4.0
    static let publish = 5.0
  }

  private enum Channel {
    static let control: UInt8 = 2
    static let command: UInt8 = 3
    static let audio: UInt8 = 4
    static let video: UInt8 = 6
  }

  private static let handshakeSize = 1536
  private static let closeTimeout: TimeInterval = 0.8

  private let address: RtmpAddress
  private let key: String
  private let queue: DispatchQueue
  private let connection: NWConnection
  private var step = Step.opening
  private var reader = RtmpChunkReader()
  private var handshake = Data()
  private var streamId: UInt32 = 0
  private var received: UInt64 = 0
  private var acknowledged: UInt64 = 0
  private var windowSize: UInt64 = 2_500_000

  /// Called on the queue, each at most once.
  var onReady: () -> Void = {}
  var onEnd: (Failure) -> Void = { _ in }

  init(address: RtmpAddress, key: String, queue: DispatchQueue) {
    self.address = address
    self.key = key
    self.queue = queue
    let tcp = NWProtocolTCP.Options()
    tcp.noDelay = true
    connection = NWConnection(
      host: NWEndpoint.Host(address.host), port: NWEndpoint.Port(rawValue: address.port)!,
      using: NWParameters(tls: address.isSecure ? NWProtocolTLS.Options() : nil, tcp: tcp))
  }

  func start(timeout: TimeInterval) {
    connection.stateUpdateHandler = { [weak self] state in
      guard let self else { return }
      switch state {
      case .ready:
        self.sendHandshake()
      case .waiting, .failed:
        self.end()
      default:
        break
      }
    }
    connection.start(queue: queue)
    queue.asyncAfter(deadline: .now() + timeout) { [weak self] in
      if let self, self.step != .ready { self.end() }
    }
  }

  /// Sends sound, video or metadata after `onReady`.
  func send(
    _ type: UInt8, timestamp: UInt32, payload: Data, sent: @escaping (Bool) -> Void = { _ in }
  ) {
    guard step == .ready else { return sent(false) }
    let message = RtmpMessage(
      type: type, timestamp: timestamp, streamId: streamId, payload: payload)
    let channel = type == RtmpMessage.Kind.video ? Channel.video : Channel.audio
    connection.send(
      content: message.chunks(channel: channel),
      completion: .contentProcessed { [weak self] error in
        sent(error == nil)
        if error != nil { self?.end() }
      })
  }

  /// Drops the connection without telling the server.
  func cancel() {
    step = .closed
    connection.stateUpdateHandler = nil
    connection.cancel()
  }

  /// Tells the platform that the broadcast ended.
  func finish(_ completion: @escaping () -> Void) {
    guard step == .ready else {
      cancel()
      return completion()
    }
    var finished = false
    let finish = {
      guard !finished else { return }
      finished = true
      self.cancel()
      completion()
    }
    send(command: "FCUnpublish", 6, [.null, .string(key)])
    send(command: "deleteStream", 7, [.null, .number(Double(streamId))])
    connection.send(
      content: nil, contentContext: .finalMessage, isComplete: true,
      completion: .contentProcessed { _ in finish() })
    queue.asyncAfter(deadline: .now() + Self.closeTimeout, execute: finish)
  }

  // MARK: Protocol

  private func end() {
    guard step != .closed else { return }
    let failure: Failure =
      step == .opening ? .unreachable : step == .ready ? .lost : .rejected
    cancel()
    onEnd(failure)
  }

  private func sendHandshake() {
    guard step == .opening else { return }
    step = .handshake
    var hello = Data([3])
    hello.append(Data(count: 8))
    hello.append(contentsOf: (0..<Self.handshakeSize - 8).map { _ in UInt8.random(in: 0...255) })
    connection.send(content: hello, completion: .idempotent)
    receive()
  }

  private func receive() {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) {
      [weak self] data, _, isComplete, error in
      guard let self, self.step != .closed else { return }
      if let data, !data.isEmpty {
        do {
          try self.handle(data)
        } catch {
          return self.end()
        }
      }
      if isComplete || error != nil { return self.end() }
      if self.step != .closed { self.receive() }
    }
  }

  private func handle(_ data: Data) throws {
    received += UInt64(data.count)
    var data = data
    if step == .handshake {
      handshake.append(data)
      let whole = 1 + 2 * Self.handshakeSize
      guard handshake.count >= whole else { return }
      guard handshake.first == 3 else { throw RtmpChunkReader.InvalidData() }
      connection.send(
        content: Data(handshake[1..<1 + Self.handshakeSize]), completion: .idempotent)
      data = Data(handshake.dropFirst(whole))
      handshake = Data()
      step = .connecting
      send(
        command: "connect", Transaction.connect,
        [
          .object([
            "app": .string(address.app), "type": .string("nonprivate"),
            "flashVer": .string("FMLE/3.0 (compatible; Albino)"), "tcUrl": .string(address.url),
          ])
        ])
    }
    for message in try reader.read(data) where step != .closed { handle(message) }
    if received - acknowledged >= windowSize / 2, step != .closed {
      acknowledged = received
      send(control: RtmpMessage.Kind.acknowledgement, UInt32(truncatingIfNeeded: received))
    }
  }

  private func handle(_ message: RtmpMessage) {
    var payload = ByteReader(message.payload)
    switch message.type {
    case RtmpMessage.Kind.windowSize:
      if let size = payload.integer(4), size > 0 { windowSize = size }
    case RtmpMessage.Kind.peerBandwidth:
      if let size = payload.integer(4) {
        send(control: RtmpMessage.Kind.windowSize, UInt32(size))
      }
    case RtmpMessage.Kind.userControl:
      // A ping has to be answered with its time.
      if payload.integer(2) == 6, let time = payload.data(4) {
        write(
          RtmpMessage(type: RtmpMessage.Kind.userControl, payload: Data([0, 7]) + time),
          channel: Channel.control)
      }
    case RtmpMessage.Kind.command:
      handle(command: AmfValue.decode(message.payload))
    default:
      break
    }
  }

  private func handle(command values: [AmfValue]) {
    guard case .string(let name)? = values.first else { return }
    var transaction = 0.0
    if values.count > 1, case .number(let number) = values[1] { transaction = number }
    switch (name, transaction) {
    case ("_result", Transaction.connect) where step == .connecting:
      step = .creating
      send(control: RtmpMessage.Kind.chunkSize, UInt32(RtmpMessage.chunkSize))
      // Some servers need these two and others ignore them.
      send(command: "releaseStream", Transaction.release, [.null, .string(key)])
      send(command: "FCPublish", Transaction.prepare, [.null, .string(key)])
      send(command: "createStream", Transaction.create, [.null])
    case ("_result", Transaction.create) where step == .creating:
      guard values.count > 3, case .number(let id) = values[3],
        let streamId = UInt32(exactly: id)
      else { return end() }
      self.streamId = streamId
      step = .publishing
      send(
        command: "publish", Transaction.publish, [.null, .string(key), .string("live")],
        stream: streamId)
    case ("_error", Transaction.connect), ("_error", Transaction.create),
      ("_error", Transaction.publish):
      end()
    case ("onStatus", _):
      guard case .object(let info)? = values.last else { return }
      if info["level"] == .string("error") {
        end()
      } else if step == .publishing, info["code"] == .string("NetStream.Publish.Start") {
        step = .ready
        onReady()
      }
    default:
      break
    }
  }

  private func send(
    command: String, _ transaction: Double, _ values: [AmfValue], stream: UInt32 = 0
  ) {
    let payload = AmfValue.encode([.string(command), .number(transaction)] + values)
    // The server expects chunks of 128 bytes until it was told otherwise.
    write(
      RtmpMessage(type: RtmpMessage.Kind.command, streamId: stream, payload: payload),
      channel: Channel.command, chunkSize: step == .connecting ? 128 : RtmpMessage.chunkSize)
  }

  private func send(control type: UInt8, _ value: UInt32) {
    var payload = Data()
    payload.appendBigEndian(value)
    write(RtmpMessage(type: type, payload: payload), channel: Channel.control)
  }

  private func write(
    _ message: RtmpMessage, channel: UInt8, chunkSize: Int = RtmpMessage.chunkSize
  ) {
    connection.send(
      content: message.chunks(channel: channel, chunkSize: chunkSize), completion: .idempotent)
  }
}
