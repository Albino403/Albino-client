import FlutterMacOS
import XCTest

@testable import albino_client

final class PlatformHandlerTests: HandlerTestCase {
  func testDescribesThisProcess() throws {
    let info = try XCTUnwrap(call(PlatformHandler(), "platform.getInfo") as? [String: Any])
    XCTAssertEqual(info["operatingSystem"] as? String, "macos")
    XCTAssertEqual(info["processId"] as? Int, Int(getpid()))
    XCTAssertEqual(errorCode(PlatformHandler(), "platform.getInfo", 1), "invalid_arguments")
    XCTAssertTrue(
      call(PlatformHandler(), "platform.other") as? NSObject === FlutterMethodNotImplemented)
  }
}
