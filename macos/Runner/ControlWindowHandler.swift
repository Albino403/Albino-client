import Cocoa
import FlutterMacOS

/// A second Flutter window that controls the translation without taking the
/// focus from the translated program.
final class ControlWindowHandler: NativeHandler {
  private static let states: Set = ["idle", "running", "paused", "stopped", "error"]
  private static let commands: Set = [
    "pauseToggle", "original", "speech", "stop", "moveUp", "moveDown", "moveLeft", "moveRight",
    "moveReset", "windowClosed",
  ]
  static let width: CGFloat = 360
  static let expandedHeight: CGFloat = 464
  static let collapsedHeight: CGFloat = 56

  private weak var owner: NSWindow?
  private let send: (String) -> Void
  private var panel: NSPanel?
  private var engine: FlutterEngine?
  private(set) var channel: FlutterMethodChannel?
  private var resizeObserver: NSObjectProtocol?
  private var snapshot: [String: Any] = [:]
  private var revision = 0
  private var height = expandedHeight
  /// The user dragged the window, so it stays where it is.
  private var moved = false

  /// `send` receives the commands of the control window.
  init(owner: NSWindow?, send: @escaping (String) -> Void) {
    self.owner = owner
    self.send = send
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "controlWindow.sync":
      guard let state = call.arguments as? [String: Any] else {
        return result(Self.error("invalid_control_state", "Expected a control state."))
      }
      snapshot = state
      // A new Dart owner may restart its own sequence.
      revision += 1
      snapshot["revision"] = revision
      channel?.invokeMethod("controlWindow.state", arguments: snapshot)
      result(nil)
    case "controlWindow.update":
      guard let state = call.arguments as? String, Self.states.contains(state) else {
        return result(Self.error("invalid_control_state", "Unknown translation state."))
      }
      result(nil)
    case "controlWindow.show":
      guard show() else {
        return result(Self.error("control_window_failed", "Cannot show the control window."))
      }
      result(nil)
    case "controlWindow.hide":
      panel?.orderOut(nil)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func close() {
    if let resizeObserver { NotificationCenter.default.removeObserver(resizeObserver) }
    resizeObserver = nil
    channel?.setMethodCallHandler(nil)
    channel = nil
    panel?.close()
    panel = nil
    engine?.shutDownEngine()
    engine = nil
  }

  /// Calls from the control window itself.
  func handleControl(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let invalid = Self.error("invalid_control_command", "Unsupported command.")
    switch call.method {
    case "controlWindow.snapshot":
      result(snapshot)
    case "controlWindow.command":
      guard let command = call.arguments as? String, Self.commands.contains(command) else {
        return result(invalid)
      }
      if command == "windowClosed" { panel?.orderOut(nil) }
      send(command)
      result(nil)
    case "controlWindow.collapse":
      guard let collapsed = call.arguments as? Bool else { return result(invalid) }
      height = collapsed ? Self.collapsedHeight : Self.expandedHeight
      resize()
      result(nil)
    case "controlWindow.drag":
      // Answered first, because dragging lasts until the button is released.
      result(nil)
      drag()
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: Window

  private func show() -> Bool {
    if panel == nil {
      let engine = FlutterEngine(name: "albino.control", project: nil)
      guard engine.run(withEntrypoint: "controlMain") else {
        engine.shutDownEngine()
        return false
      }
      let channel = FlutterMethodChannel(
        name: NativeChannel.name, binaryMessenger: engine.binaryMessenger)
      channel.setMethodCallHandler { [weak self] call, result in
        self?.handleControl(call, result: result) ?? result(FlutterMethodNotImplemented)
      }
      let controller = FlutterViewController(engine: engine, nibName: nil, bundle: nil)
      // The window never becomes active, but its buttons still react to the mouse.
      controller.mouseTrackingMode = .always
      self.engine = engine
      self.channel = channel
      panel = makePanel(controller)
      place()
      resizeObserver = NotificationCenter.default.addObserver(
        forName: NSWindow.didResizeNotification, object: owner, queue: .main
      ) { [weak self] _ in
        guard let self, !self.moved, self.owner?.isMiniaturized == false else { return }
        self.place()
      }
    }
    panel?.orderFrontRegardless()
    return true
  }

  private func makePanel(_ controller: NSViewController) -> NSPanel {
    let panel = NSPanel(
      contentRect: CGRect(x: 0, y: 0, width: Self.width, height: height),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.contentViewController = controller
    panel.title = "Albino Controls"
    panel.hasShadow = true
    // Above the overlay, which would otherwise cover it.
    panel.level = .popUpMenu
    panel.hidesOnDeactivate = false
    panel.becomesKeyOnlyIfNeeded = true
    panel.isReleasedWhenClosed = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    return panel
  }

  private func place() {
    guard let panel, let screen = owner?.screen ?? NSScreen.main ?? NSScreen.screens.first else {
      return
    }
    panel.setFrame(
      Self.frame(beside: owner?.frame ?? .zero, in: screen.visibleFrame, height: height),
      display: true)
  }

  /// Sits beside the main window when there is room. Otherwise uses a bottom
  /// corner so that the main window's own controls stay reachable.
  static func frame(beside main: CGRect, in work: CGRect, height: CGFloat) -> CGRect {
    let gap: CGFloat = 12
    var x = work.maxX - width - gap
    var y = work.minY + gap
    if main.maxX + gap + width <= work.maxX {
      x = main.maxX + gap
      y = max(min(main.maxY, work.maxY) - height, y)
    } else if main.maxY - (y + height) >= 400 {
      // Below the sidebar menu, which ends about 400 points down.
      x = max(main.minX, work.minX) + gap
    }
    return CGRect(x: x, y: y, width: width, height: height)
  }

  private func resize() {
    guard let panel else { return }
    guard moved, let work = (panel.screen ?? NSScreen.main)?.visibleFrame else {
      place()
      return
    }
    // Keep the picked position, but never expand past the screen.
    let y = min(max(panel.frame.maxY - height, work.minY), work.maxY - height)
    panel.setFrame(
      CGRect(x: panel.frame.minX, y: y, width: Self.width, height: height), display: true)
  }

  private func drag() {
    guard let panel else { return }
    let start = panel.frame.origin
    if let event = NSApp.currentEvent, event.window === panel,
      [.leftMouseDown, .leftMouseDragged].contains(event.type)
    {
      panel.performDrag(with: event)
    } else if NSEvent.pressedMouseButtons & 1 != 0,
      let event = NSEvent.mouseEvent(
        with: .leftMouseDown, location: panel.mouseLocationOutsideOfEventStream,
        modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
    {
      panel.performDrag(with: event)
    }
    if panel.frame.origin != start { moved = true }
  }

  private static func error(_ code: String, _ message: String) -> FlutterError {
    FlutterError(code: code, message: message, details: nil)
  }
}
