import Cocoa

/// A window above all programs that neither takes clicks nor the focus.
final class ClickThroughPanel: NSPanel {
  init(contentView: NSView) {
    super.init(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    level = .statusBar
    ignoresMouseEvents = true
    // Panels disappear by default while another program is used.
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    animationBehavior = .none
    // Also shown above programs that are full screen on their own space.
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    self.contentView = contentView
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  // Targets may be partly outside of the screen or under the menu bar.
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }

  /// Moves this window to `rect`, whose origin is the top left corner of the
  /// main display.
  func place(at rect: CGRect) {
    let height = CGDisplayBounds(CGMainDisplayID()).height
    setFrame(
      CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height),
      display: true)
  }
}
