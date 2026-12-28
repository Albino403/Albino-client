import FlutterMacOS
import XCTest

@testable import albino_client

final class ServerTokenHandlerTests: HandlerTestCase {
  private let handler = ServerTokenHandler(service: "Albino/Test/\(UUID().uuidString)")
  private let server = "https://one.example.test"

  override func tearDown() {
    _ = call(handler, "serverToken.delete", ["server": server])
  }

  func testKeepsOneTokenPerServer() {
    XCTAssertNil(call(handler, "serverToken.read", ["server": server]))
    XCTAssertNil(call(handler, "serverToken.write", ["server": server, "token": "first"]))
    XCTAssertNil(call(handler, "serverToken.write", ["server": server, "token": "second"]))
    XCTAssertEqual(call(handler, "serverToken.read", ["server": server]) as? String, "second")
    XCTAssertNil(call(handler, "serverToken.read", ["server": "https://two.example.test"]))
    XCTAssertNil(call(handler, "serverToken.delete", ["server": server]))
    XCTAssertNil(call(handler, "serverToken.read", ["server": server]))
    // Deleting a missing token is not a failure.
    XCTAssertNil(call(handler, "serverToken.delete", ["server": server]))
  }

  func testRejectsInvalidArguments() {
    XCTAssertEqual(errorCode(handler, "serverToken.read"), "invalid_arguments")
    XCTAssertEqual(
      errorCode(handler, "serverToken.write", ["server": server, "token": ""]),
      "invalid_arguments")
    let long = String(repeating: "a", count: 513)
    XCTAssertEqual(
      errorCode(handler, "serverToken.write", ["server": server, "token": long]),
      "invalid_arguments")
  }
}
