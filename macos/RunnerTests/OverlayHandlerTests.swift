import Cocoa
import XCTest

@testable import albino_client

final class OverlayHandlerTests: HandlerTestCase {
  private let handler = OverlayHandler()

  override func tearDown() { handler.close() }

  private func status(_ key: String) -> AnyHashable? {
    (call(handler, "overlay.getStatus") as? [String: Any])?[key] as? AnyHashable
  }

  func testReadsWindowHandles() {
    XCTAssertEqual(OverlayHandler.parseHandle("42"), 42)
    XCTAssertEqual(OverlayHandler.parseHandle("0x2A"), 42)
    for text in ["", " 42", "-42", "+42", "42a", "0x"] {
      XCTAssertNil(OverlayHandler.parseHandle(text), text)
    }
    XCTAssertNil(OverlayHandler.parseHandle(42))
  }

  func testRejectsInvalidTargets() {
    XCTAssertEqual(errorCode(handler, "overlay.start"), "invalid_target")
    XCTAssertEqual(errorCode(handler, "overlay.attach", "4294967295"), "invalid_target")
    XCTAssertEqual(errorCode(handler, "overlay.attachMonitor", 1), "invalid_target")
    XCTAssertEqual(errorCode(handler, "overlay.show"), "overlay_not_created")
    XCTAssertEqual(errorCode(handler, "overlay.setFrame", [:] as [String: Any]), "invalid_frame")
  }

  func testDoesNotCoverItsOwnWindows() {
    let window = NSWindow(
      contentRect: CGRect(x: 0, y: 0, width: 100, height: 100), styleMask: .borderless,
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.orderFrontRegardless()
    defer { window.close() }
    XCTAssertEqual(
      errorCode(handler, "overlay.attach", String(window.windowNumber)), "invalid_target")
  }

  func testFollowsAMonitor() {
    let display = CGMainDisplayID()
    let monitor = CaptureTargetID.monitor(display).handle
    XCTAssertNil(call(handler, "overlay.attachMonitor", monitor))
    XCTAssertEqual(status("state"), "attached")
    XCTAssertNil(call(handler, "overlay.start"))
    XCTAssertEqual(status("tracking"), true)
    // Suspended when the test host happens to be the active program.
    XCTAssertTrue(["visible", "suspended"].contains(status("state")))
    let scale = DisplayInfo.all().first { $0.id == display }?.scale ?? 1
    XCTAssertEqual(status("width"), Int(CGDisplayBounds(display).width * scale))
    XCTAssertNil(call(handler, "overlay.hide"))
    XCTAssertEqual(status("state"), "hidden")
    XCTAssertEqual(status("visible"), false)
    XCTAssertNil(call(handler, "overlay.stop"))
    XCTAssertEqual(status("state"), "attached")
    XCTAssertNil(call(handler, "overlay.detach"))
    XCTAssertEqual(status("state"), "idle")
  }

  func testPanelLetsClicksThrough() {
    let panel = ClickThroughPanel(contentView: NSView())
    panel.place(at: CGRect(x: 10, y: 20, width: 300, height: 200))
    XCTAssertTrue(panel.ignoresMouseEvents)
    XCTAssertFalse(panel.canBecomeKey)
    XCTAssertFalse(panel.hidesOnDeactivate)
    XCTAssertEqual(panel.frame.maxY, CGDisplayBounds(CGMainDisplayID()).height - 20)
  }
}
