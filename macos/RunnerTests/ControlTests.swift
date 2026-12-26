import Cocoa
import FlutterMacOS
import XCTest

@testable import albino_client

final class ControlTests: HandlerTestCase {
  private var commands: [String] = []

  private func bindings(modifiers: Int = 7) -> [[String: Any]] {
    // Keys that nothing else uses, so that the test works while the app runs.
    ["pauseToggle", "original", "visibility", "stop"].enumerated().map {
      ["command": $1, "key": 0x36 + $0, "modifiers": modifiers | 8]
    }
  }

  func testRegistersShortcuts() {
    let handler = HotkeyHandler { _ in }
    defer { handler.close() }
    XCTAssertNil(call(handler, "hotkey.register", bindings()))
    // Registering again replaces the earlier ones.
    XCTAssertNil(call(handler, "hotkey.register", bindings()))
    let other = HotkeyHandler { _ in }
    defer { other.close() }
    XCTAssertEqual(errorCode(other, "hotkey.register", bindings()), "hotkey_registration_failed")
    XCTAssertNil(call(handler, "hotkey.unregister"))
    XCTAssertNil(call(other, "hotkey.register", bindings()))
  }

  func testRejectsInvalidShortcuts() {
    let handler = HotkeyHandler { _ in }
    var twice = bindings()
    twice[1]["command"] = "pauseToggle"
    var unknown = bindings()
    unknown[0]["key"] = 0xFF
    var plain = bindings()
    plain[0]["modifiers"] = 0
    for list in [twice, unknown, plain, Array(bindings().prefix(3))] {
      XCTAssertEqual(errorCode(handler, "hotkey.register", list), "hotkey_registration_failed")
    }
  }

  func testPlacesTheControlWindow() {
    let work = CGRect(x: 0, y: 50, width: 1920, height: 1000)
    func frame(_ main: CGRect, _ height: CGFloat = 464) -> CGRect {
      ControlWindowHandler.frame(beside: main, in: work, height: height)
    }
    // Beside the main window, with equal top edges.
    let side = frame(CGRect(x: 100, y: 200, width: 1280, height: 800))
    XCTAssertEqual(side, CGRect(x: 1392, y: 536, width: 360, height: 464))
    // Without space beside it at the lower right corner.
    let corner = frame(CGRect(x: 600, y: 100, width: 1280, height: 800))
    XCTAssertEqual(corner.origin, CGPoint(x: 1548, y: 62))
    // Below the menu of a large main window.
    let below = frame(CGRect(x: 0, y: 50, width: 1920, height: 1000))
    XCTAssertEqual(below.origin, CGPoint(x: 12, y: 62))
  }

  func testControlsFromTheSecondWindow() throws {
    let handler = ControlWindowHandler(owner: nil) { self.commands.append($0) }
    defer { handler.close() }
    XCTAssertEqual(errorCode(handler, "controlWindow.update", "other"), "invalid_control_state")
    XCTAssertEqual(errorCode(handler, "controlWindow.sync"), "invalid_control_state")
    XCTAssertNil(call(handler, "controlWindow.update", "running"))
    XCTAssertNil(
      call(handler, "controlWindow.sync", ["state": "running", "revision": 9] as [String: Any]))
    XCTAssertNil(call(handler, "controlWindow.show"))
    let panel = try XCTUnwrap(NSApp.windows.first { $0.title == "Albino Controls" })
    XCTAssertTrue(panel.isVisible)
    XCTAssertFalse(panel.isKeyWindow)
    XCTAssertEqual(panel.frame.size, CGSize(width: 360, height: 464))

    // The Dart code of the window answers once its engine runs.
    let deadline = Date().addingTimeInterval(20)
    var connected = false
    while !connected && Date() < deadline {
      handler.channel?.invokeMethod("controlWindow.state", arguments: ["revision": 0]) {
        connected = !($0 is FlutterError) && $0 as? NSObject !== FlutterMethodNotImplemented
      }
      RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    }
    XCTAssertTrue(connected)

    func control(_ method: String, _ arguments: Any? = nil) -> Any? {
      var answer: Any?
      handler.handleControl(FlutterMethodCall(methodName: method, arguments: arguments)) {
        answer = $0
      }
      return answer
    }
    // The native side counts, because Dart may start again from one.
    let snapshot = try XCTUnwrap(control("controlWindow.snapshot") as? [String: Any])
    XCTAssertEqual(snapshot["revision"] as? Int, 1)
    let top = panel.frame.maxY
    XCTAssertNil(control("controlWindow.collapse", true))
    XCTAssertEqual(panel.frame.height, 56)
    XCTAssertLessThanOrEqual(panel.frame.maxY, top)
    XCTAssertNil(control("controlWindow.command", "pauseToggle"))
    XCTAssertEqual(
      (control("controlWindow.command", "start") as? FlutterError)?.code,
      "invalid_control_command")
    XCTAssertNil(control("controlWindow.command", "windowClosed"))
    XCTAssertFalse(panel.isVisible)
    XCTAssertEqual(commands, ["pauseToggle", "windowClosed"])
  }
}
