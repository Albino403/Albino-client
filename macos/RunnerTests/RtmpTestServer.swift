import Foundation
import Network
import XCTest

@testable import albino_client

/// An RTMP server on this computer that keeps what it receives.
final class RtmpTestServer {
  enum Behavior {
    case accept
    /// Refuses the key.
    case reject
    /// Accepts the key and hangs up after the first picture.
    case hangUp
  }

  private final class Peer {
    let connection: NWConnection
    var reader = RtmpChunkReader()
    var handshake = Data()
    var isGreeted = false
    init(_ connection: NWConnection) { self.connection = connection }
  }

  private let behavior: Behavior
  private let listener: NWListener
  private let queue = DispatchQueue(label: "albino.test.rtmp")
  private var peers: [Peer] = []
  private let lock = NSLock()
  private var received: [RtmpMessage] = []
  private var accepted = 0

  init(_ behavior: Behavior = .accept) throws {
    self.behavior = behavior
    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    listener = try NWListener(using: parameters)
    let ready = DispatchSemaphore(value: 0)
    listener.stateUpdateHandler = { if $0 == .ready { ready.signal() } }
    listener.newConnectionHandler = { [weak self] in self?.accept($0) }
    listener.start(queue: queue)
    XCTAssertEqual(ready.wait(timeout: .now() + 5), .success)
  }

  var address: RtmpAddress { RtmpAddress("rtmp://127.0.0.1:\(listener.port!.rawValue)/live2/")! }
  var messages: [RtmpMessage] { lock.withLock { received } }
  var connections: Int { lock.withLock { accepted } }

  var commands: [[AmfValue]] {
    messages.filter { $0.type == RtmpMessage.Kind.command }.map { AmfValue.decode($0.payload) }
  }

  func messages(_ type: UInt8) -> [RtmpMessage] { messages.filter { $0.type == type } }

  func stop() {
    queue.sync {
      listener.cancel()
      peers.forEach { $0.connection.cancel() }
    }
  }

  private func accept(_ connection: NWConnection) {
    lock.withLock { accepted += 1 }
    let peer = Peer(connection)
    peers.append(peer)
    connection.start(queue: queue)
    receive(peer)
  }

  private func receive(_ peer: Peer) {
    peer.connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) {
      [weak self] data, _, isComplete, error in
      guard let self else { return }
      if let data { self.handle(data, from: peer) }
      if !isComplete && error == nil { self.receive(peer) }
    }
  }

  private func handle(_ data: Data, from peer: Peer) {
    var data = data
    if !peer.isGreeted {
      peer.handshake.append(data)
      guard peer.handshake.count >= 1 + 2 * 1536 || !peer.handshake.isEmpty else { return }
      if peer.handshake.count >= 1537, peer.handshake.count - data.count < 1537 {
        // Version, own random bytes and the client's bytes.
        peer.connection.send(
          content: Data([3]) + Data(count: 1536) + peer.handshake[1..<1537],
          completion: .idempotent)
      }
      guard peer.handshake.count >= 1 + 2 * 1536 else { return }
      peer.isGreeted = true
      data = Data(peer.handshake.dropFirst(1 + 2 * 1536))
    }
    do {
      for message in try peer.reader.read(data) { answer(message, to: peer) }
    } catch {
      XCTFail("The client sent invalid chunks.")
    }
  }

  private func answer(_ message: RtmpMessage, to peer: Peer) {
    lock.withLock { received.append(message) }
    if behavior == .hangUp, message.type == RtmpMessage.Kind.video {
      return peer.connection.cancel()
    }
    guard message.type == RtmpMessage.Kind.command else { return }
    let values = AmfValue.decode(message.payload)
    guard values.count > 1, case .string(let name) = values[0] else { return }
    switch name {
    case "connect":
      send(RtmpMessage(type: RtmpMessage.Kind.windowSize, payload: Data([0, 0, 0x40, 0])), to: peer)
      send([.string("_result"), values[1], .object([:]), .object([:])], to: peer)
      send(
        RtmpMessage(type: RtmpMessage.Kind.userControl, payload: Data([0, 6, 1, 2, 3, 4])),
        to: peer)
    case "createStream":
      send([.string("_result"), values[1], .null, .number(1)], to: peer)
    case "publish":
      let code = behavior == .reject ? "NetStream.Publish.BadName" : "NetStream.Publish.Start"
      let level = behavior == .reject ? "error" : "status"
      send(
        [
          .string("onStatus"), .number(0), .null,
          .object(["level": .string(level), "code": .string(code)]),
        ], to: peer)
    default:
      break
    }
  }

  private func send(_ values: [AmfValue], to peer: Peer) {
    send(RtmpMessage(type: RtmpMessage.Kind.command, payload: AmfValue.encode(values)), to: peer)
  }

  private func send(_ message: RtmpMessage, to peer: Peer) {
    peer.connection.send(content: message.chunks(channel: 3, chunkSize: 128), completion: .idempotent)
  }
}
