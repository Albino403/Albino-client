import CoreGraphics
import FlutterMacOS
import Foundation

final class CaptureHandler: NativeHandler {
  private var session: CaptureSession?
  /// Frame numbers go on in the next session, so that they stay unique.
  private var lastFrameId = 0
  /// Changes with every start and stop, so that a late start is dropped.
  private var generation = 0
  // Reading pixels takes several milliseconds and must not block the app.
  private let queue = DispatchQueue(label: "albino.capture.read", qos: .userInitiated)

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "capture.listTargets":
      listTargets(result)
    case "capture.start":
      start(call.map, result)
    case "capture.readFrame":
      readFrame(call.map, result)
    case "capture.readGray":
      readGray(call.map, result)
    case "capture.stop":
      stop()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func close() { stop() }

  // MARK: Targets

  private func listTargets(_ result: FlutterResult) {
    guard hasPermission() else {
      result(Self.accessDenied)
      return
    }
    let displays = DisplayInfo.all()
    let main = CGMainDisplayID()
    let monitors = displays.map { display in
      Self.target(
        .monitor(display.id), kind: "monitor", title: "Display \(display.id)",
        bounds: display.bounds, on: display, among: displays, isPrimary: display.id == main)
    }
    let windows = WindowInfo.onScreen().filter(Self.isCapturable).map { window in
      Self.target(
        .window(window.id), kind: "window", title: Self.title(of: window), bounds: window.bounds,
        on: DisplayInfo.showing(window.bounds, among: displays), among: displays,
        isPrimary: false)
    }
    result(monitors + windows)
  }

  private static func target(
    _ id: CaptureTargetID, kind: String, title: String, bounds: CGRect, on display: DisplayInfo?,
    among displays: [DisplayInfo], isPrimary: Bool
  ) -> [String: Any] {
    let pixels = ScreenGeometry.pixels(bounds, on: display, among: displays)
    return ScreenGeometry.map(pixels).merging([
      "kind": kind, "handle": id.handle, "title": title,
      "dpi": ScreenGeometry.dpi(display), "isPrimary": isPrimary,
    ]) { $1 }
  }

  static func isCapturable(_ window: WindowInfo) -> Bool {
    // The app must not offer its own windows, or translations would be read back.
    guard window.layer == 0, window.alpha > 0, window.ownerPid != getpid() else { return false }
    // Programs also keep small unnamed helper windows. Games often have a large
    // one without a title.
    return window.title.isEmpty
      ? window.bounds.width >= 200 && window.bounds.height >= 150 && !window.ownerName.isEmpty
      : window.bounds.width >= 1 && window.bounds.height >= 1
  }

  static func title(of window: WindowInfo) -> String {
    if window.title.isEmpty { return window.ownerName }
    return window.ownerName.isEmpty || window.title.contains(window.ownerName)
      ? window.title : "\(window.title) - \(window.ownerName)"
  }

  // MARK: Session

  private func hasPermission() -> Bool {
    // The first request opens the system dialog. Later ones only return.
    CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess()
  }

  private func start(_ arguments: [String: Any], _ result: @escaping FlutterResult) {
    guard
      let target = CaptureTargetID(
        kind: arguments["kind"] as? String, handle: arguments["handle"] as? Int)
    else {
      result(Self.error("invalid_arguments", "capture.start needs a target kind and handle."))
      return
    }
    stop()
    if let problem = Self.problem(with: target) {
      result(problem)
      return
    }
    guard hasPermission() else {
      result(Self.accessDenied)
      return
    }
    generation += 1
    let current = generation
    let session = CaptureSession(target: target, lastFrameId: lastFrameId)
    session.start { [weak self] started in
      guard let self, current == self.generation else {
        // Stopped or replaced meanwhile.
        session.stop()
        result(nil)
        return
      }
      guard started else {
        session.stop()
        result(Self.problem(with: target) ?? Self.failed)
        return
      }
      self.session = session
      result(nil)
    }
  }

  private func stop() {
    generation += 1
    guard let session else { return }
    lastFrameId = session.lastFrameId
    session.stop()
    self.session = nil
  }

  /// Why the target cannot be captured, or nil when it can.
  private static func problem(with target: CaptureTargetID) -> FlutterError? {
    switch target {
    case .window(let id):
      guard let window = WindowInfo.find(id) else {
        return error("capture_target_closed", "The window no longer exists.")
      }
      return window.isProtected
        ? error("capture_target_protected", "The window does not allow screen capture.") : nil
    case .monitor(let id):
      return DisplayInfo.isConnected(id)
        ? nil : error("capture_target_closed", "The monitor no longer exists.")
    }
  }

  // MARK: Frames

  private struct ReadRequest {
    var afterFrameId = 0
    var region: PixelRegion?

    /// Nil when the region is invalid.
    init?(_ arguments: [String: Any]) {
      afterFrameId = arguments["afterFrameId"] as? Int ?? 0
      guard let value = arguments["region"], !(value is NSNull) else { return }
      guard let map = value as? [String: Any], let x = map["x"] as? Int, let y = map["y"] as? Int,
        let width = map["width"] as? Int, let height = map["height"] as? Int, width > 0, height > 0
      else { return nil }
      region = PixelRegion(x: x, y: y, width: width, height: height)
    }
  }

  private func readFrame(_ arguments: [String: Any], _ result: @escaping FlutterResult) {
    guard let request = ReadRequest(arguments) else {
      result(Self.error("invalid_arguments", "The capture region is invalid."))
      return
    }
    guard let session else {
      result(Self.error("capture_not_started", "Start a capture session first."))
      return
    }
    if let problem = Self.problem(with: session.target) ?? (session.hasFailed ? Self.failed : nil) {
      stop()
      result(problem)
      return
    }
    guard let (frame, area) = newFrame(of: session, request) else {
      result(nil)
      return
    }
    guard !area.isEmpty else {
      result(
        Self.error(
          "capture_region_outside", "The capture region is outside the captured frame."))
      return
    }
    var answer = Self.geometry(of: session.target)
    queue.async {
      let read: [String: Any]? = CapturedPixels.with(frame.buffer, region: area) { pixels in
        guard let jpeg = pixels.jpeg() else { return nil }
        var values: [String: Any] = [
          "black": pixels.isBlack, "imageBytes": FlutterStandardTypedData(bytes: jpeg),
        ]
        values["gray"] = pixels.shrinkToGray()
        return values
      }
      DispatchQueue.main.async {
        guard let read else {
          result(Self.failed)
          return
        }
        answer.merge(read) { $1 }
        answer["frameId"] = frame.id
        answer["frameWidth"] = CVPixelBufferGetWidth(frame.buffer)
        answer["frameHeight"] = CVPixelBufferGetHeight(frame.buffer)
        answer["region"] = [
          "x": area.x, "y": area.y, "width": area.width, "height": area.height,
        ]
        result(answer)
      }
    }
  }

  /// Problems with the target only skip this image. `readFrame` reports them and
  /// ends the session.
  private func readGray(_ arguments: [String: Any], _ result: @escaping FlutterResult) {
    guard let request = ReadRequest(arguments) else {
      result(Self.error("invalid_arguments", "The capture region is invalid."))
      return
    }
    guard let session, session.lastFrameId > request.afterFrameId,
      Self.problem(with: session.target) == nil,
      let (frame, area) = newFrame(of: session, request), !area.isEmpty
    else {
      result(nil)
      return
    }
    queue.async {
      var gray = CapturedPixels.with(frame.buffer, region: area) { $0.shrinkToGray() }
      gray?["frameId"] = frame.id
      DispatchQueue.main.async { result(gray) }
    }
  }

  /// The newest frame and the requested part of it, or nil when there is nothing
  /// new or the window is not on the screen.
  private func newFrame(of session: CaptureSession, _ request: ReadRequest) -> (
    CaptureSession.Frame, PixelRegion
  )? {
    if case .window(let id) = session.target, WindowInfo.find(id)?.isOnScreen != true {
      return nil
    }
    session.updateSize()
    guard let frame = session.latestFrame, frame.id > request.afterFrameId else { return nil }
    let width = CVPixelBufferGetWidth(frame.buffer)
    let height = CVPixelBufferGetHeight(frame.buffer)
    let whole = PixelRegion(x: 0, y: 0, width: width, height: height)
    return (frame, (request.region ?? whole).clamped(width: width, height: height))
  }

  private static func geometry(of target: CaptureTargetID) -> [String: Any] {
    let displays = DisplayInfo.all()
    let bounds: CGRect
    let display: DisplayInfo?
    switch target {
    case .window(let id):
      bounds = WindowInfo.find(id)?.bounds ?? .zero
      display = DisplayInfo.showing(bounds, among: displays)
    case .monitor(let id):
      bounds = CGDisplayBounds(id)
      display = displays.first { $0.id == id }
    }
    return [
      "targetBounds": ScreenGeometry.map(
        ScreenGeometry.pixels(bounds, on: display, among: displays)),
      "targetHandle": target.handle, "dpi": ScreenGeometry.dpi(display),
    ]
  }

  // MARK: Errors

  private static func error(_ code: String, _ message: String) -> FlutterError {
    FlutterError(code: code, message: message, details: nil)
  }

  private static var accessDenied: FlutterError {
    error("capture_access_denied", "Screen recording is not allowed.")
  }

  private static var failed: FlutterError {
    error("capture_failed", "macOS screen capture failed.")
  }
}
