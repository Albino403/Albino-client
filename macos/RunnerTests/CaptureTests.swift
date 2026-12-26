import CoreGraphics
import FlutterMacOS
import ImageIO
import XCTest

@testable import albino_client

final class CaptureTests: HandlerTestCase {
  func testHandlesTellWindowsAndMonitorsApart() throws {
    let window = try XCTUnwrap(CaptureTargetID(kind: "window", handle: 7))
    let monitor = CaptureTargetID.monitor(7)
    XCTAssertNotEqual(window.handle, monitor.handle)
    XCTAssertEqual(CaptureTargetID(kind: "monitor", handle: monitor.handle), monitor)
    XCTAssertNil(CaptureTargetID(kind: "monitor", handle: 7))
    XCTAssertNil(CaptureTargetID(kind: "window", handle: monitor.handle))
    XCTAssertNil(CaptureTargetID(kind: "window", handle: 0))
    XCTAssertNil(CaptureTargetID(kind: nil, handle: 7))
  }

  func testDisplaysWithDifferentScalesDoNotOverlapInPixels() {
    let main = DisplayInfo(
      id: 1, bounds: CGRect(x: 0, y: 0, width: 1440, height: 900), scale: 2)
    let second = DisplayInfo(
      id: 2, bounds: CGRect(x: 1440, y: 0, width: 1920, height: 1080), scale: 1)
    let displays = [main, second]
    func pixels(_ rect: CGRect) -> CGRect {
      ScreenGeometry.pixels(
        rect, on: DisplayInfo.showing(rect, among: displays), among: displays)
    }
    XCTAssertEqual(pixels(main.bounds), CGRect(x: 0, y: 0, width: 2880, height: 1800))
    XCTAssertEqual(pixels(second.bounds), CGRect(x: 2880, y: 0, width: 1920, height: 1080))
    // Positions inside a display use its own pixels.
    XCTAssertEqual(
      pixels(CGRect(x: 1540, y: 50, width: 300, height: 200)),
      CGRect(x: 2980, y: 50, width: 300, height: 200))
    XCTAssertEqual(
      pixels(CGRect(x: 100, y: 50, width: 300, height: 200)),
      CGRect(x: 200, y: 100, width: 600, height: 400))
  }

  func testRegionsAreLimitedToTheFrame() {
    let region = PixelRegion(x: -10, y: 90, width: 50, height: 50)
    XCTAssertEqual(
      region.clamped(width: 100, height: 100), PixelRegion(x: 0, y: 90, width: 40, height: 10))
    XCTAssertTrue(
      PixelRegion(x: 200, y: 0, width: 10, height: 10).clamped(width: 100, height: 100).isEmpty)
    XCTAssertEqual(
      PixelRegion(x: 5, y: 5, width: .max, height: .max).clamped(width: 100, height: 100),
      PixelRegion(x: 5, y: 5, width: 95, height: 95))
  }

  private func withPixels(
    width: Int, height: Int, padding: Int = 0, fill: (Int, Int) -> UInt8,
    _ check: (CapturedPixels) -> Void
  ) {
    let stride = width * 4 + padding
    var bytes = [UInt8](repeating: 0, count: stride * height)
    for y in 0..<height {
      for x in 0..<width {
        for channel in 0..<3 { bytes[y * stride + x * 4 + channel] = fill(x, y) }
      }
    }
    bytes.withUnsafeBufferPointer {
      check(CapturedPixels(base: $0.baseAddress!, stride: stride, width: width, height: height))
    }
  }

  func testShrinksToGray() throws {
    withPixels(width: 2562, height: 4, padding: 24, fill: { x, _ in x < 1281 ? 40 : 200 }) {
      let gray = $0.shrinkToGray()
      XCTAssertEqual(gray?["scale"] as? Int, 3)
      XCTAssertEqual(gray?["width"] as? Int, 854)
      XCTAssertEqual(gray?["height"] as? Int, 1)
      let pixels = (gray?["pixels"] as? FlutterStandardTypedData)?.data
      XCTAssertEqual(pixels?.count, 854)
      XCTAssertEqual(pixels?.first, 40)
      XCTAssertEqual(pixels?.last, 200)
    }
  }

  func testFindsBlackFramesButIgnoresCorners() {
    withPixels(width: 300, height: 300, fill: { _, _ in 8 }) { XCTAssertTrue($0.isBlack) }
    withPixels(width: 300, height: 300, fill: { x, y in x == 0 && y == 0 ? 200 : 0 }) {
      XCTAssertTrue($0.isBlack)
    }
    withPixels(width: 300, height: 300, fill: { x, y in x == 150 && y == 150 ? 200 : 0 }) {
      XCTAssertFalse($0.isBlack)
    }
  }

  func testEncodesJpeg() throws {
    var encoded: Data?
    withPixels(width: 33, height: 17, padding: 12, fill: { _, _ in 120 }) { encoded = $0.jpeg() }
    let source = try XCTUnwrap(CGImageSourceCreateWithData(XCTUnwrap(encoded) as CFData, nil))
    let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
    XCTAssertEqual(image.width, 33)
    XCTAssertEqual(image.height, 17)
  }

  private func window(_ values: [String: Any]) throws -> WindowInfo {
    let bounds = CGRect(x: 0, y: 0, width: 800, height: 600).dictionaryRepresentation
    let defaults: [String: Any] = [
      kCGWindowNumber as String: 5, kCGWindowOwnerPID as String: 1,
      kCGWindowOwnerName as String: "Game", kCGWindowBounds as String: bounds,
    ]
    return try XCTUnwrap(WindowInfo(defaults.merging(values) { $1 }))
  }

  func testOffersOnlyWindowsOfOtherPrograms() throws {
    XCTAssertTrue(CaptureHandler.isCapturable(try window([:])))
    XCTAssertFalse(
      CaptureHandler.isCapturable(try window([kCGWindowOwnerPID as String: Int(getpid())])))
    XCTAssertFalse(CaptureHandler.isCapturable(try window([kCGWindowLayer as String: 25])))
    let small = CGRect(x: 0, y: 0, width: 60, height: 20).dictionaryRepresentation
    XCTAssertFalse(CaptureHandler.isCapturable(try window([kCGWindowBounds as String: small])))
    XCTAssertEqual(CaptureHandler.title(of: try window([:])), "Game")
    XCTAssertEqual(
      CaptureHandler.title(of: try window([kCGWindowName as String: "Level 1"])), "Level 1 - Game")
    XCTAssertEqual(
      CaptureHandler.title(of: try window([kCGWindowName as String: "Game 2"])), "Game 2")
    XCTAssertTrue(try window([kCGWindowSharingState as String: 0]).isProtected)
  }

  func testReportsInvalidRequests() {
    let handler = CaptureHandler()
    XCTAssertEqual(errorCode(handler, "capture.start", ["kind": "window"]), "invalid_arguments")
    XCTAssertEqual(
      errorCode(handler, "capture.start", ["kind": "window", "handle": Int(UInt32.max)]),
      "capture_target_closed")
    XCTAssertEqual(errorCode(handler, "capture.readFrame"), "capture_not_started")
    XCTAssertEqual(
      errorCode(handler, "capture.readFrame", ["region": ["x": 0, "y": 0, "width": 0, "height": 5]]),
      "invalid_arguments")
    XCTAssertNil(call(handler, "capture.readGray"))
    XCTAssertNil(call(handler, "capture.stop"))
  }
}
