import Foundation

/// A failure with a stable code for Dart. Never contains the stream address.
struct StreamError: Error, Equatable {
  let code: String
}

struct StreamVideoFormat {
  var width: Int
  var height: Int
  var fps: Int
  var bitrateKbps: Int
}

struct StreamPacket {
  enum Kind { case video, audio }

  var kind: Kind
  /// Seconds since the start of the broadcast.
  var time: Double
  var data: Data
  /// The decoder settings of a key frame, or nil for other pictures.
  var keyFrame: Data?
}

/// Sends encoded packets to an RTMP(S) server and connects again after a failure.
/// The address and key never leave this class.
final class StreamOutput {
  enum State: String { case connecting, live, reconnecting, failed }

  struct Status {
    var state = State.connecting
    /// A stable code when the state is failed.
    var error: String?
    var reconnects = 0
    var sentBytes = 0
    var sentFrames = 0
    var droppedFrames = 0
  }

  struct Timing {
    /// For connecting, and for a server that takes no more data.
    var timeout: TimeInterval = 10
    var retryDelay: TimeInterval = 3
    /// Platforms accept a wrong key first and hang up shortly after.
    var liveAfter: TimeInterval = 2
    var confirmedAfter: TimeInterval = 10
  }

  private static let maxAttempts = 20
  private static let maxUnconfirmedAttempts = 3
  /// About 3 seconds of video and sound at 30 fps.
  private static let maxQueued = 240
  /// Pictures wait at most this long for sound of the same time.
  private static let maxOrderDelay = 1.0
  /// Messages given to the network at once.
  private static let maxInFlight = 8

  private let address: RtmpAddress
  private let key: String
  private let format: StreamVideoFormat
  private let timing: Timing
  private let queue = DispatchQueue(label: "albino.stream.output", qos: .userInteractive)

  private let lock = NSLock()
  // Guarded by `lock`.
  private var current = Status()
  private var keyFrameWanted = false

  // Used only on `queue`.
  private var client: RtmpClient?
  private var stopping = false
  private var confirmed = false
  private var attempts = 0
  private var connectedAt: TimeInterval?
  /// Time of the first picture of this connection.
  private var firstTime: Double?
  private var sentKeyFrame: Data?
  private var waiting: [StreamPacket] = []
  private var ready: [StreamPacket] = []
  /// Whether everything until the next key frame is dropped.
  private var skipping = false
  private var skippedUntil = -Double.infinity
  private var newestVideo = -Double.infinity
  private var newestAudio = -Double.infinity
  private var inFlight = 0
  private var lastProgress: TimeInterval = 0
  private var watchdog: DispatchSourceTimer?

  init(
    address: RtmpAddress, key: String, format: StreamVideoFormat, timing: Timing = Timing()
  ) {
    self.address = address
    self.key = key
    self.format = format
    self.timing = timing
  }

  func start() { queue.async { self.connect() } }

  var status: Status { lock.withLock { current } }

  /// True once after a connection needs a fresh key frame.
  func takeKeyFrameRequest() -> Bool {
    lock.withLock {
      defer { keyFrameWanted = false }
      return keyFrameWanted
    }
  }

  /// Packets are dropped while there is no connection or it is too slow.
  func push(_ packet: StreamPacket) {
    queue.async { self.add(packet) }
  }

  /// Ends the broadcast and calls `completion` after about a second at most.
  func stop(_ completion: @escaping () -> Void) {
    queue.async {
      self.stopping = true
      self.endConnection()
      guard let client = self.client else { return completion() }
      self.client = nil
      client.finish(completion)
    }
  }

  // MARK: Connection

  private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

  private func change(_ body: (inout Status) -> Void) { lock.withLock { body(&current) } }

  private func connect() {
    guard !stopping else { return }
    let client = RtmpClient(address: address, key: key, queue: queue)
    self.client = client
    client.onReady = { [weak self] in self?.connected() }
    client.onEnd = { [weak self] in self?.disconnected($0) }
    client.start(timeout: timing.timeout)
  }

  private func connected() {
    connectedAt = now
    lastProgress = now
    let metadata = AmfValue.encode([
      .string("@setDataFrame"), .string("onMetaData"),
      .object([
        "width": .number(Double(format.width)), "height": .number(Double(format.height)),
        "framerate": .number(Double(format.fps)),
        "videodatarate": .number(Double(format.bitrateKbps)), "videocodecid": .number(7),
        "audiodatarate": .number(Double(StreamAudioFormat.bitrate / 1000)),
        "audiosamplerate": .number(StreamAudioFormat.sampleRate), "audiosamplesize": .number(16),
        "audiocodecid": .number(10), "stereo": .bool(true), "encoder": .string("Albino"),
      ]),
    ])
    client?.send(RtmpMessage.Kind.metadata, timestamp: 0, payload: metadata)
    lock.withLock { keyFrameWanted = true }
    let watchdog = DispatchSource.makeTimerSource(queue: queue)
    watchdog.schedule(deadline: .now() + 0.25, repeating: 0.25)
    watchdog.setEventHandler { [weak self] in self?.checkConnection() }
    watchdog.resume()
    self.watchdog = watchdog
  }

  private func checkConnection() {
    guard let connectedAt else { return }
    if inFlight > 0 && now - lastProgress > timing.timeout {
      // The server takes nothing anymore.
      client?.cancel()
      disconnected(.lost)
      return
    }
    guard status.sentFrames > 0 else { return }
    if confirmed || now - connectedAt >= timing.liveAfter { change { $0.state = .live } }
    if now - connectedAt >= timing.confirmedAfter { confirmed = true }
  }

  private func endConnection() {
    watchdog?.cancel()
    watchdog = nil
    connectedAt = nil
    firstTime = nil
    sentKeyFrame = nil
    waiting = []
    ready = []
    skipping = false
    inFlight = 0
  }

  private func disconnected(_ failure: RtmpClient.Failure) {
    guard !stopping else { return }
    let duration = connectedAt.map { now - $0 }
    client = nil
    endConnection()
    if let duration {
      if duration >= timing.confirmedAfter { attempts = 0 }
    } else if status.sentFrames == 0 {
      // Nothing was ever sent, so waiting would not help.
      return fail(failure == .unreachable ? "stream_connect_failed" : "stream_rejected")
    }
    attempts += 1
    guard attempts < (confirmed ? Self.maxAttempts : Self.maxUnconfirmedAttempts) else {
      return fail(confirmed ? "stream_network_lost" : "stream_rejected")
    }
    change { $0.state = confirmed ? .reconnecting : .connecting }
    queue.asyncAfter(deadline: .now() + timing.retryDelay) { [weak self] in
      guard let self, !self.stopping else { return }
      self.change { $0.reconnects += 1 }
      self.connect()
    }
  }

  private func fail(_ code: String) {
    change {
      $0.state = .failed
      $0.error = code
    }
  }

  // MARK: Packets

  private func add(_ packet: StreamPacket) {
    guard connectedAt != nil else { return }
    if firstTime != nil, waiting.count + ready.count >= Self.maxQueued {
      // The connection is too slow. Skip ahead instead of falling behind.
      let dropped = (waiting + ready).filter { $0.kind == .video }.count
      change { $0.droppedFrames += dropped }
      waiting = []
      ready = []
      skipping = true
      lock.withLock { keyFrameWanted = true }
    }
    if firstTime == nil || skipping {
      guard packet.keyFrame != nil else {
        if packet.kind == .video && skipping { change { $0.droppedFrames += 1 } }
        return
      }
      skipping = false
      skippedUntil = packet.time
      newestVideo = packet.time
      if firstTime == nil {
        firstTime = packet.time
        newestAudio = -.infinity
      }
    }
    // Sound from before the first picture.
    guard packet.time >= skippedUntil else {
      if packet.kind == .audio { newestAudio = max(newestAudio, packet.time) }
      return order()
    }
    switch packet.kind {
    case .video: newestVideo = max(newestVideo, packet.time)
    case .audio: newestAudio = max(newestAudio, packet.time)
    }
    let index = waiting.lastIndex { $0.time <= packet.time }.map { $0 + 1 } ?? 0
    waiting.insert(packet, at: index)
    order()
  }

  /// Players expect pictures and sound in the order of their time.
  private func order() {
    let known = max(
      min(newestVideo, newestAudio), max(newestVideo, newestAudio) - Self.maxOrderDelay)
    let count = waiting.prefix { $0.time <= known }.count
    ready.append(contentsOf: waiting.prefix(count))
    waiting.removeFirst(count)
    sendNext()
  }

  private func sendNext() {
    while inFlight < Self.maxInFlight, !ready.isEmpty, let client, let firstTime {
      let packet = ready.removeFirst()
      let timestamp = UInt32(
        truncatingIfNeeded: Int64(((packet.time - firstTime) * 1000).rounded()))
      var payload: Data
      switch packet.kind {
      case .video:
        if let settings = packet.keyFrame, settings != sentKeyFrame {
          if sentKeyFrame == nil {
            client.send(
              RtmpMessage.Kind.audio, timestamp: timestamp,
              payload: Data([0xAF, 0]) + StreamAudioFormat.decoderSettings)
          }
          client.send(
            RtmpMessage.Kind.video, timestamp: timestamp,
            payload: Data([0x17, 0, 0, 0, 0]) + settings)
          sentKeyFrame = settings
        }
        payload = Data([packet.keyFrame == nil ? 0x27 : 0x17, 1, 0, 0, 0])
      case .audio:
        payload = Data([0xAF, 1])
      }
      payload.append(packet.data)
      inFlight += 1
      let bytes = packet.data.count
      client.send(
        packet.kind == .video ? RtmpMessage.Kind.video : RtmpMessage.Kind.audio,
        timestamp: timestamp, payload: payload
      ) { [weak self, weak client] sent in
        guard let self, sent, client === self.client else { return }
        self.inFlight -= 1
        self.lastProgress = self.now
        self.change {
          $0.sentBytes += bytes
          if packet.kind == .video { $0.sentFrames += 1 }
        }
        self.sendNext()
      }
    }
  }
}
