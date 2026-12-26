import FlutterMacOS
import Foundation

final class PlatformHandler: NativeHandler {
  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "platform.getInfo" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard call.arguments == nil else {
      result(
        FlutterError(
          code: "invalid_arguments",
          message: "platform.getInfo does not accept arguments.", details: nil))
      return
    }
    result([
      "operatingSystem": "macos",
      "nativeApiVersion": 1,
      "processId": Int(ProcessInfo.processInfo.processIdentifier),
      "is64BitProcess": MemoryLayout<Int>.size == 8,
    ])
  }

  func close() {}
}
