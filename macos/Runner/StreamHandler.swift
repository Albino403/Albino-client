import CoreGraphics
import FlutterMacOS
import Foundation

final class StreamHandler: NativeHandler {
  private static let maxCaptions = 256
  private static let maxTextBytes = 2000
  /// Ending a broadcast takes about a second when the server does not answer.
  private static let closeTimeout = 1.5

  private var session: StreamSession?
  /// Broadcasts that still say goodbye to their server.
  private let closing = DispatchGroup()
  /// Changes with every start and stop, so that a late start is dropped.
  private var generation = 0

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "stream.start":
      start(call.map, result)
    case "stream.status":
      guard let session else {
        result(Self.error("stream_not_started", "Start a broadcast first."))
        return
      }
      result(session.status)
    case "stream.setCaptions":
      guard let captions = Self.captions(call.map) else {
        result(Self.error("invalid_stream_captions", "Invalid captions."))
        return
      }
      session?.setCaptions(captions)
      result(nil)
    case "stream.readPreview":
      result(session?.takePreview().map(FlutterStandardTypedData.init(bytes:)))
    case "stream.stop":
      stop()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func close() {
    stop()
    _ = closing.wait(timeout: .now() + Self.closeTimeout)
  }

  private func stop() {
    generation += 1
    guard let session else { return }
    self.session = nil
    closing.enter()
    session.stop { [closing] in closing.leave() }
  }

  private func start(_ arguments: [String: Any], _ result: @escaping FlutterResult) {
    guard let settings = Self.settings(arguments) else {
      // Never repeats the arguments: they contain the stream key.
      result(Self.error("invalid_stream_arguments", "Invalid broadcast settings."))
      return
    }
    stop()
    if let problem = CaptureHandler.problem(with: settings.target) {
      result(problem)
      return
    }
    guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
      result(Self.error("capture_access_denied", "Screen recording is not allowed."))
      return
    }
    let current = generation
    // A platform can refuse a key that is still in use.
    closing.notify(queue: .main) { [weak self] in
      if let self, current == self.generation {
        let session = StreamSession(settings)
        self.session = session
        session.start()
      }
      result(nil)
    }
  }

  // MARK: Arguments

  static func settings(_ map: [String: Any]) -> StreamSession.Settings? {
    guard
      let target = CaptureTargetID(kind: map["kind"] as? String, handle: map["handle"] as? Int),
      let address = (map["address"] as? String).flatMap(RtmpAddress.init),
      let key = map["key"] as? String, !key.isEmpty, key.utf8.count <= 1024,
      let microphone = map["microphone"] as? Bool,
      let width = map["width"] as? Int, (320...1920).contains(width), width % 2 == 0,
      let height = map["height"] as? Int, (180...1080).contains(height), height % 2 == 0,
      let fps = map["fps"] as? Int, (1...60).contains(fps),
      let bitrate = map["bitrateKbps"] as? Int, (500...20000).contains(bitrate)
    else { return nil }
    return StreamSession.Settings(
      target: target,
      format: StreamVideoFormat(width: width, height: height, fps: fps, bitrateKbps: bitrate),
      microphone: microphone, address: address, key: key)
  }

  static func captions(_ map: [String: Any]) -> StreamCaptions? {
    guard let items = map["items"] as? [Any], items.count <= maxCaptions,
      let width = number(map["frameWidth"], in: 0...100_000), width > 0,
      let height = number(map["frameHeight"], in: 0...100_000), height > 0
    else { return nil }
    var captions = StreamCaptions(frameSize: CGSize(width: width, height: height), items: [])
    for value in items {
      guard let item = value as? [String: Any], let text = item["text"] as? String,
        text.utf8.count <= maxTextBytes, let x = number(item["x"], in: -100_000...100_000),
        let y = number(item["y"], in: -100_000...100_000),
        let width = number(item["width"], in: 0...100_000), width > 0,
        let height = number(item["height"], in: 0...100_000), height > 0
      else { return nil }
      captions.items.append(
        StreamCaption(text: text, box: CGRect(x: x, y: y, width: width, height: height)))
    }
    return captions
  }

  /// Nil for other values, also for NaN.
  private static func number(_ value: Any?, in range: ClosedRange<Double>) -> Double? {
    (value as? NSNumber).map(\.doubleValue).flatMap { range.contains($0) ? $0 : nil }
  }

  private static func error(_ code: String, _ message: String) -> FlutterError {
    FlutterError(code: code, message: message, details: nil)
  }
}
