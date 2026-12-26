import Cocoa
import XCTest

@testable import albino_client

final class CaptionHandlerTests: HandlerTestCase {
  func testPlacesTheCaptionAtTheBottomOfTheArea() {
    let view = CaptionView()
    view.text = "안녕하세요"
    let area = CGRect(x: 100, y: 50, width: 1000, height: 1000)
    let box = view.layout(in: area)
    XCTAssertEqual(box.midX, area.midX, accuracy: 1)
    XCTAssertEqual(box.maxY, 990, accuracy: 1)

    view.original = "Hello"
    XCTAssertGreaterThan(view.layout(in: area).height, box.height)
    view.text = String(repeating: "긴 자막 ", count: 200)
    let long = view.layout(in: area)
    XCTAssertLessThanOrEqual(long.width, 801)
    XCTAssertTrue(area.contains(long))
  }

  func testShowsAndHides() {
    let handler = CaptionHandler()
    defer { handler.close() }
    XCTAssertEqual(errorCode(handler, "caption.show", ["text": ""]), "invalid_caption")
    XCTAssertNil(call(handler, "caption.show", ["text": "안녕하세요", "original": "Hello"]))
    XCTAssertNil(call(handler, "caption.hide"))
  }
}
