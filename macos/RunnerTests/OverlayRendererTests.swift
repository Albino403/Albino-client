import Cocoa
import XCTest

@testable import albino_client

final class OverlayRendererTests: XCTestCase {
  private let renderer = OverlayRenderer()
  private let size = CGSize(width: 800, height: 600)

  private func item(
    _ text: String, _ x: Double, _ y: Double, _ width: Double, _ height: Double,
    tilt: [String: Any]? = nil
  ) -> [String: Any] {
    var item: [String: Any] = [
      "text": "source", "translatedText": text, "confidence": 0.9,
      "bbox": ["x": x, "y": y, "width": width, "height": height],
    ]
    item["tilt"] = tilt
    return item
  }

  private func frame(_ id: Int, _ items: [[String: Any]], width: Int = 800, height: Int = 600)
    -> [String: Any]
  {
    ["frameId": id, "captureInfo": ["width": width, "height": height], "items": items]
  }

  func testAcceptsOnlyNewerValidFrames() {
    XCTAssertEqual(renderer.setFrame(nil), .invalid)
    XCTAssertEqual(renderer.setFrame(frame(1, [], width: 0)), .invalid)
    let many = Array(repeating: item("글", 0, 0, 10, 10), count: 257)
    XCTAssertEqual(renderer.setFrame(frame(1, many)), .invalid)
    XCTAssertEqual(renderer.setFrame(frame(5, [])), .accepted)
    XCTAssertEqual(renderer.setFrame(frame(5, [])), .stale)
    renderer.clear()
    XCTAssertEqual(renderer.setFrame(frame(0, [])), .accepted)
  }

  func testSkipsInvalidItemsAndClipsToTheFrame() {
    var unsure = item("글", 0, 0, 100, 40)
    unsure["confidence"] = 1.5
    let items = [
      unsure, item("", 0, 0, 100, 40), item("밖", 900, 0, 100, 40), item("글", 0, 0, -5, 40),
      item("걸침", 750, -10, 100, 40),
    ]
    XCTAssertEqual(renderer.setFrame(frame(1, items)), .accepted)
    let placed = renderer.layout(in: size, scale: 1)
    XCTAssertEqual(placed.map(\.text), ["걸침"])
    XCTAssertEqual(placed.first?.box, CGRect(x: 750, y: 0, width: 50, height: 30))
  }

  func testScalesToTheTarget() {
    _ = renderer.setFrame(frame(1, [item("설정", 100, 60, 200, 40)]))
    let placed = renderer.layout(in: CGSize(width: 1600, height: 1200), scale: 2)
    XCTAssertEqual(placed.first?.box, CGRect(x: 200, y: 120, width: 400, height: 80))
    XCTAssertGreaterThan(placed[0].fontSize, 32)
    XCTAssertLessThanOrEqual(placed[0].fontSize, 64)
  }

  func testLongTextUsesTheSmallestReadableSize() {
    let text = String(repeating: "아주 긴 번역 문장 ", count: 20)
    _ = renderer.setFrame(frame(1, [item(text, 0, 0, 60, 20)]))
    XCTAssertEqual(renderer.layout(in: size, scale: 1).first?.fontSize, 8)
  }

  func testLargerTextStaysInsideAndApart() {
    let menu = (0..<5).map { item("메뉴 항목 \($0)", 0, Double($0) * 45, 120, 30) }
    _ = renderer.setFrame(frame(1, menu))
    let before = renderer.layout(in: size, scale: 1)
    XCTAssertTrue(renderer.setStyle(["textScale": 2, "highContrast": false]))
    let after = renderer.layout(in: size, scale: 1)
    XCTAssertTrue(zip(before, after).allSatisfy { $1.fontSize > $0.fontSize })
    for (index, placed) in after.enumerated() {
      XCTAssertTrue(CGRect(origin: .zero, size: size).contains(placed.box))
      for other in after.dropFirst(index + 1) {
        XCTAssertTrue(placed.box.insetBy(dx: 0.01, dy: 0.01).intersection(other.box).isNull)
      }
    }
  }

  func testOffsetKeepsTextInside() {
    _ = renderer.setFrame(frame(1, [item("글", 10, 10, 100, 40), item("글", 300, 300, 100, 40)]))
    XCTAssertTrue(renderer.setOffset(["x": -0.1, "y": 0.1]))
    XCTAssertEqual(
      renderer.layout(in: size, scale: 1).map(\.box.origin),
      [CGPoint(x: 0, y: 70), CGPoint(x: 220, y: 360)])
    XCTAssertFalse(renderer.setOffset(["x": 0.6, "y": 0]))
  }

  func testRejectsInvalidStyles() {
    XCTAssertFalse(renderer.setStyle(["textScale": 2.5, "highContrast": true]))
    XCTAssertFalse(renderer.setStyle(["textScale": 1]))
    XCTAssertFalse(
      renderer.setColors(["textColor": -1, "backgroundColor": 0, "backgroundOpacity": 1] as [String: Any]))
    XCTAssertFalse(
      renderer.setColors(["textColor": 0, "backgroundColor": 0, "backgroundOpacity": 1.1] as [String: Any]))
    XCTAssertEqual(renderer.style["textScale"] as? Double, 1)
  }

  /// The color of a pixel as red, green, blue and alpha.
  private func draw(_ points: [CGPoint]) throws -> [[UInt8]] {
    let width = Int(size.width), height = Int(size.height)
    let context = try XCTUnwrap(
      CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.translateBy(x: 0, y: size.height)
    context.scaleBy(x: 1, y: -1)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    renderer.draw(in: size, scale: 1)
    NSGraphicsContext.restoreGraphicsState()
    let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
    return points.map { point in
      let start = Int(point.y) * width * 4 + Int(point.x) * 4
      return (0..<4).map { bytes[start + $0] }
    }
  }

  func testDrawsBoxesAndLeavesTheRestClear() throws {
    _ = renderer.setFrame(frame(1, [item("글", 100, 100, 200, 40)]))
    let end = CGPoint(x: 295, y: 135), outside = CGPoint(x: 500, y: 400)
    XCTAssertEqual(try draw([end, outside]), [[23, 27, 39, 255], [0, 0, 0, 0]])

    XCTAssertTrue(
      renderer.setColors([
        "textColor": 0xFFFFFF, "backgroundColor": 0xFF0000, "backgroundOpacity": 0.5,
      ] as [String: Any]))
    let red = try draw([end])[0]
    XCTAssertEqual(Int(red[0]), 128, accuracy: 1)
    XCTAssertEqual(Int(red[3]), 128, accuracy: 1)

    // High contrast ignores the colors and adds a white border.
    XCTAssertTrue(renderer.setStyle(["textScale": 1, "highContrast": true]))
    XCTAssertEqual(
      try draw([end, CGPoint(x: 300, y: 120)]), [[0, 0, 0, 255], [255, 255, 255, 255]])
  }

  func testDrawsSlantedText() throws {
    let tilt: [String: Any] = [
      "angle": 90, "centerX": 400, "centerY": 300, "width": 200, "height": 40,
    ]
    _ = renderer.setFrame(frame(1, [item("글", 380, 200, 40, 200, tilt: tilt)]))
    let box = try XCTUnwrap(renderer.layout(in: size, scale: 1).first?.box)
    XCTAssertEqual(box.minX, 380, accuracy: 0.01)
    XCTAssertEqual(box.height, 200, accuracy: 0.01)
    let pixels = try draw([CGPoint(x: 400, y: 390), CGPoint(x: 490, y: 300)])
    XCTAssertEqual(pixels, [[23, 27, 39, 255], [0, 0, 0, 0]])
  }
}
