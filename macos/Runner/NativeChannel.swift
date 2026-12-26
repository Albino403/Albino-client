import Cocoa
import FlutterMacOS

/// One feature of the channel. Every method of it starts with the same prefix.
protocol NativeHandler: AnyObject {
  /// Must call `result` exactly once, on the main thread.
  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult)

  /// Frees everything the feature holds. Called when the app closes.
  func close()
}

/// Routes the methods of `albino/native` to their features.
///
/// Names, arguments and error codes are the same as in the Windows runner.
final class NativeChannel {
  static let name = "albino/native"

  private let channel: FlutterMethodChannel
  private let handlers: [String: NativeHandler]

  init(messenger: FlutterBinaryMessenger, window: NSWindow) {
    let channel = FlutterMethodChannel(name: NativeChannel.name, binaryMessenger: messenger)
    let send = { (command: String) in
      channel.invokeMethod("control.command", arguments: command)
    }
    self.channel = channel
    handlers = [
      "audio": AudioHandler(),
      "caption": CaptionHandler(),
      "capture": CaptureHandler(),
      "controlWindow": ControlWindowHandler(owner: window, send: send),
      "hotkey": HotkeyHandler(send: send),
      "overlay": OverlayHandler(),
      "platform": PlatformHandler(),
      "serverToken": ServerTokenHandler(),
      "speech": SpeechHandler(),
      "stream": StreamHandler(),
    ]
    channel.setMethodCallHandler { [weak self] call, result in
      self?.route(call, result: result) ?? result(FlutterMethodNotImplemented)
    }
  }

  func close() {
    channel.setMethodCallHandler(nil)
    handlers.values.forEach { $0.close() }
  }

  private func route(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let feature = String(call.method.prefix { $0 != "." })
    guard let handler = handlers[feature] else {
      result(FlutterMethodNotImplemented)
      return
    }
    handler.handle(call, result: result)
  }
}

extension FlutterMethodCall {
  /// The named arguments, or none when the caller sent something else.
  var map: [String: Any] { arguments as? [String: Any] ?? [:] }
}
