import FlutterMacOS
import XCTest

@testable import albino_client

class HandlerTestCase: XCTestCase {
  /// The answer of `handler`, waiting for it when it comes later.
  func call(_ handler: NativeHandler, _ method: String, _ arguments: Any? = nil) -> Any? {
    let answered = expectation(description: method)
    var answer: Any?
    handler.handle(FlutterMethodCall(methodName: method, arguments: arguments)) {
      XCTAssertTrue(Thread.isMainThread)
      answer = $0
      answered.fulfill()
    }
    wait(for: [answered], timeout: 10)
    return answer
  }

  func errorCode(_ handler: NativeHandler, _ method: String, _ arguments: Any? = nil) -> String? {
    (call(handler, method, arguments) as? FlutterError)?.code
  }
}
