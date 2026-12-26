import Cocoa
import FlutterMacOS

/// Shows what is said in a video at the bottom of it.
final class CaptionHandler: NativeHandler {
  private static let maxLength = 1000
  private static let followInterval: TimeInterval = 0.25

  private let view = CaptionView()
  private var panel: ClickThroughPanel?
  private var timer: Timer?
  private var target: CGWindowID?
  /// Where the caption is shown when its target is not on the screen.
  private var display: CGDirectDisplayID?
  private var area = CGRect.zero

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "caption.show":
      guard let text = Self.text(call.map["text"]) else {
        result(
          FlutterError(code: "invalid_caption", message: "Expected a caption text.", details: nil))
        return
      }
      view.text = text
      view.original = Self.text(call.map["original"]) ?? ""
      target = (call.map["targetHandle"] as? Int).flatMap(CGWindowID.init(exactly:))
      guard show() else {
        hide()
        result(
          FlutterError(code: "caption_failed", message: "Cannot show the caption.", details: nil))
        return
      }
      result(nil)
    case "caption.hide":
      hide()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func close() { hide() }

  private static func text(_ value: Any?) -> String? {
    guard let text = value as? String, !text.isEmpty else { return nil }
    return String(text.prefix(maxLength))
  }

  private func show() -> Bool {
    if panel == nil {
      panel = ClickThroughPanel(contentView: view)
      let timer = Timer(timeInterval: Self.followInterval, repeats: true) { [weak self] _ in
        _ = self?.place(textChanged: false)
      }
      RunLoop.main.add(timer, forMode: .common)
      self.timer = timer
    }
    return place(textChanged: true)
  }

  private func hide() {
    timer?.invalidate()
    timer = nil
    panel?.close()
    panel = nil
  }

  private func place(textChanged: Bool) -> Bool {
    guard let panel, let next = findArea() else { return false }
    guard textChanged || next != area else { return true }
    area = next
    let box = view.layout(in: next)
    guard !box.isEmpty else { return false }
    panel.place(at: box)
    view.needsDisplay = true
    panel.orderFrontRegardless()
    return true
  }

  /// In points. The origin is the top left corner of the main display.
  private func findArea() -> CGRect? {
    // A video keeps its caption while another program is used beside it.
    if let target, let window = WindowInfo.find(target), window.isOnScreen,
      !window.bounds.isEmpty
    {
      return window.bounds
    }
    let displays = DisplayInfo.all()
    let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
    // Using this app must not move the caption away from the video.
    if display == nil || pid != getpid() {
      let window = WindowInfo.onScreen().first { $0.ownerPid == pid && $0.layer == 0 }
      display =
        window.flatMap { DisplayInfo.showing($0.bounds, among: displays)?.id }
        ?? CGMainDisplayID()
    }
    guard let bounds = displays.first(where: { $0.id == display })?.bounds else {
      display = nil  // Disconnected. Chosen again on the next call.
      return nil
    }
    return Self.withoutDock(bounds)
  }

  /// The part of a display that the menu bar and the Dock leave free.
  private static func withoutDock(_ bounds: CGRect) -> CGRect {
    let height = CGDisplayBounds(CGMainDisplayID()).height
    for screen in NSScreen.screens {
      let frame = screen.frame
      guard frame.minX == bounds.minX, height - frame.maxY == bounds.minY else { continue }
      let free = screen.visibleFrame
      return CGRect(x: free.minX, y: height - free.maxY, width: free.width, height: free.height)
    }
    return bounds
  }
}

final class CaptionView: NSView {
  var text = ""
  var original = ""
  private var fontSize: CGFloat = 18
  private var padding: CGFloat { (fontSize / 2).rounded(.down) }

  override var isFlipped: Bool { true }

  /// Chooses the font size for `area` and returns the box for the caption.
  func layout(in area: CGRect) -> CGRect {
    fontSize = min(max((area.height * 0.035).rounded(.down), 18), 80)
    let limit = max(1, area.width * 0.8 - 2 * padding)
    let lines = [originalLine, textLine].map { Self.measure($0, width: limit) }
    let width = lines.map(\.width).max() ?? 0
    let height = lines.map(\.height).reduce(0, +)
    guard width > 0, height > 0 else { return .zero }
    let box = CGSize(width: width + 2 * padding, height: min(height + 2 * padding, area.height))
    return CGRect(
      x: (area.midX - box.width / 2).rounded(),
      y: max(area.minY, (area.maxY - area.height * 0.06 - box.height).rounded()),
      width: box.width, height: box.height)
  }

  override func draw(_ dirtyRect: NSRect) {
    NSColor(white: 0, alpha: 0.85).setFill()
    bounds.fill()
    var area = bounds.insetBy(dx: padding, dy: padding)
    for line in [originalLine, textLine] where line.length > 0 {
      line.draw(with: area, options: [.usesLineFragmentOrigin, .usesFontLeading])
      let height = Self.measure(line, width: area.width).height
      area.origin.y += height
      area.size.height = max(0, area.height - height)
    }
  }

  private var textLine: NSAttributedString {
    Self.line(text, font: .boldSystemFont(ofSize: fontSize), color: .white)
  }

  private var originalLine: NSAttributedString {
    Self.line(
      original, font: .systemFont(ofSize: max((fontSize * 0.7).rounded(.down), 12)),
      color: NSColor(white: 210 / 255, alpha: 1))
  }

  private static func line(_ text: String, font: NSFont, color: NSColor) -> NSAttributedString {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    paragraph.lineBreakStrategy = .hangulWordPriority
    return NSAttributedString(
      string: text,
      attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph])
  }

  private static func measure(_ line: NSAttributedString, width: CGFloat) -> CGSize {
    guard line.length > 0 else { return .zero }
    let size = line.boundingRect(
      with: CGSize(width: width, height: .greatestFiniteMagnitude),
      options: [.usesLineFragmentOrigin, .usesFontLeading]
    ).size
    return CGSize(width: size.width.rounded(.up), height: size.height.rounded(.up))
  }
}
