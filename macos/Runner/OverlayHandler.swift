import Cocoa
import FlutterMacOS

/// Shows translations over a window or monitor and follows it.
final class OverlayHandler: NativeHandler {
  private enum State: String {
    case idle, attached, visible, hidden, suspended
    case targetClosed = "target_closed"
  }

  private static let trackingInterval: TimeInterval = 0.25

  private let renderer = OverlayRenderer()
  private var panel: ClickThroughPanel?
  private var timer: Timer?
  private var target: CaptureTargetID?
  private var targetPid: pid_t = 0
  private var state = State.idle
  private var requestedVisible = false
  private var minimized = false
  /// In points. The origin is the top left corner of the main display.
  private var bounds = CGRect.zero
  private var isVisible: Bool { panel?.isVisible ?? false }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    func fail(_ code: String, _ message: String) {
      result(FlutterError(code: code, message: message, details: nil))
    }
    switch call.method {
    case "overlay.setFrame":
      switch renderer.setFrame(call.arguments) {
      case .invalid:
        return fail("invalid_frame", "Invalid translation frame.")
      case .stale:
        return result(false)
      case .accepted:
        redraw()
        return result(true)
      }
    case "overlay.clearFrame":
      renderer.clear()
      redraw()
    case "overlay.setStyle":
      guard renderer.setStyle(call.arguments) else {
        return fail("invalid_style", "Expected a text scale and contrast flag.")
      }
      redraw()
    case "overlay.setColors":
      guard renderer.setColors(call.arguments) else {
        return fail("invalid_style", "Expected two colors and an opacity.")
      }
      redraw()
    case "overlay.setOffset":
      guard renderer.setOffset(call.arguments) else {
        return fail("invalid_offset", "Expected offsets from -0.5 to 0.5.")
      }
      redraw()
    case "overlay.getStyle":
      return result(renderer.style)
    case "overlay.getStatus":
      return result(status)
    case "overlay.attachMonitor":
      guard let id = CaptureTargetID(kind: "monitor", handle: call.arguments as? Int), attach(id)
      else {
        return fail("invalid_target", "Target must be a connected monitor.")
      }
    case "overlay.attach":
      guard let handle = Self.parseHandle(call.arguments),
        let id = CaptureTargetID(kind: "window", handle: handle), attach(id)
      else {
        return fail("invalid_target", "Target must be a valid external top-level window.")
      }
    case "overlay.attachForeground":
      guard let window = Self.foregroundWindow(), attach(.window(window.id)) else {
        return fail("invalid_target", "Target must be a valid external top-level window.")
      }
    case "overlay.detach":
      closePanel()
      target = nil
      state = .idle
    case "overlay.start":
      guard let target, Self.isValid(target, pid: targetPid) else {
        return fail("invalid_target", "Attach a valid target first.")
      }
      createPanel()
      requestedVisible = true
      startTracking()
    case "overlay.stop", "overlay.close":
      closePanel()
      state = target == nil ? .idle : .attached
    case "overlay.create":
      createPanel()
    case "overlay.show", "overlay.hide":
      guard panel != nil else {
        return fail("overlay_not_created", "Create the overlay first.")
      }
      requestedVisible = call.method == "overlay.show"
      if timer != nil {
        updateTarget()
      } else {
        setVisible(requestedVisible)
        state = requestedVisible ? .visible : .hidden
      }
    default:
      return result(FlutterMethodNotImplemented)
    }
    result(nil)
  }

  func close() { closePanel() }

  // MARK: Target

  /// Reads a decimal or 0x window number.
  static func parseHandle(_ value: Any?) -> Int? {
    guard let text = value as? String, let first = text.first, first.isNumber else { return nil }
    return text.lowercased().hasPrefix("0x") ? Int(text.dropFirst(2), radix: 16) : Int(text)
  }

  private static func foregroundWindow() -> WindowInfo? {
    let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
    return WindowInfo.onScreen().first { $0.ownerPid == pid && $0.layer == 0 }
  }

  private static func isValid(_ target: CaptureTargetID, pid: pid_t) -> Bool {
    switch target {
    case .window(let id): return WindowInfo.find(id)?.ownerPid == pid
    case .monitor(let id): return DisplayInfo.isConnected(id)
    }
  }

  private func attach(_ id: CaptureTargetID) -> Bool {
    switch id {
    case .window(let number):
      guard let window = WindowInfo.find(number), window.ownerPid != getpid() else { return false }
      targetPid = window.ownerPid
      bounds = window.bounds
      minimized = !window.isOnScreen
    case .monitor(let number):
      guard DisplayInfo.isConnected(number) else { return false }
      targetPid = 0
      bounds = CGDisplayBounds(number)
      minimized = false
    }
    stopTracking()
    target = id
    requestedVisible = false
    setVisible(false)
    state = .attached
    return true
  }

  private func startTracking() {
    stopTracking()
    let timer = Timer(timeInterval: Self.trackingInterval, repeats: true) { [weak self] _ in
      self?.updateTarget()
    }
    // Keeps following while a menu is open or a window is moved.
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer
    updateTarget()
  }

  private func stopTracking() {
    timer?.invalidate()
    timer = nil
  }

  private func targetClosed() {
    closePanel()
    target = nil
    state = .targetClosed
  }

  private func updateTarget() {
    guard timer != nil, let panel, let target else { return }
    let active: Bool
    let next: CGRect
    switch target {
    case .window(let id):
      guard let window = WindowInfo.find(id), window.ownerPid == targetPid else {
        return targetClosed()
      }
      minimized = !window.isOnScreen
      next = window.bounds
      active = !minimized && !next.isEmpty && Self.isInFront(window)
    case .monitor(let id):
      guard DisplayInfo.isConnected(id) else { return targetClosed() }
      next = CGDisplayBounds(id)
      active = !Self.usesThisApp(on: id)
    }
    if active && next != bounds || panel.frame.size != next.size {
      bounds = next
      panel.place(at: next)
      redraw()
    }
    setVisible(active && requestedVisible)
    state = isVisible ? .visible : requestedVisible ? .suspended : .hidden
  }

  /// Whether the user works in `window`. Small windows of the same program, such
  /// as tooltips and status bars, do not count as being in front of it.
  private static func isInFront(_ window: WindowInfo) -> Bool {
    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == window.ownerPid else {
      return false
    }
    let area = window.bounds.width * window.bounds.height
    return !WindowInfo.onScreen().prefix { $0.id != window.id }.contains { other in
      guard other.ownerPid == window.ownerPid, other.layer == 0, other.alpha > 0 else {
        return false
      }
      let common = other.bounds.intersection(window.bounds)
      return !common.isNull && common.width * common.height * 4 > area
    }
  }

  /// Every program on a monitor is translated, but the overlay must not cover
  /// this app while the user works in it.
  private static func usesThisApp(on display: CGDirectDisplayID) -> Bool {
    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid(),
      let window = WindowInfo.onScreen().first(where: { $0.ownerPid == getpid() && $0.layer == 0 })
    else { return false }
    return DisplayInfo.showing(window.bounds, among: DisplayInfo.all())?.id == display
  }

  // MARK: Window

  private func createPanel() {
    guard panel == nil else { return }
    let panel = ClickThroughPanel(contentView: OverlayView(renderer: renderer))
    let start = target == nil ? CGRect(x: 100, y: 100, width: 480, height: 256) : bounds
    panel.place(at: start)
    self.panel = panel
  }

  private func closePanel() {
    stopTracking()
    panel?.close()
    panel = nil
    requestedVisible = false
  }

  private func setVisible(_ visible: Bool) {
    guard let panel, panel.isVisible != visible else { return }
    if visible { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
  }

  private func redraw() { panel?.contentView?.needsDisplay = true }

  private var status: [String: Any] {
    let displays = DisplayInfo.all()
    let display = DisplayInfo.showing(bounds, among: displays)
    let pixels = ScreenGeometry.pixels(bounds, on: display, among: displays)
    return ScreenGeometry.map(pixels).merging([
      "state": state.rawValue, "tracking": timer != nil, "visible": isVisible,
      "minimized": target != nil && minimized,
      // macOS always composes windows above full screen programs.
      "exclusiveFullscreen": false, "dpi": ScreenGeometry.dpi(display),
    ]) { $1 }
  }
}

private final class OverlayView: NSView {
  private let renderer: OverlayRenderer

  init(renderer: OverlayRenderer) {
    self.renderer = renderer
    super.init(frame: .zero)
  }

  required init?(coder: NSCoder) { nil }

  override var isFlipped: Bool { true }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    guard renderer.hasFrame else {
      drawExamples()
      return
    }
    let scale = window?.backingScaleFactor ?? 1
    context.scaleBy(x: 1 / scale, y: 1 / scale)
    renderer.draw(
      in: CGSize(width: bounds.width * scale, height: bounds.height * scale), scale: scale)
  }

  /// Shown until the first translation arrives, as on Windows.
  private func drawExamples() {
    for (index, label) in ["안녕하세요", "게임 시작", "설정", "종료"].enumerated() {
      (label as NSString).draw(
        at: CGPoint(x: 16, y: 16 + 56 * index),
        withAttributes: [.font: NSFont.systemFont(ofSize: 32), .foregroundColor: NSColor.white])
    }
  }
}
