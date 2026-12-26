import CoreGraphics
import FlutterMacOS

/// Owns the single active recording of the system sound.
final class AudioHandler: NativeHandler {
  private var session: AudioSession?
  /// Changes with every start and stop, so that a late start is dropped.
  private var generation = 0

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "audio.start":
      start(result)
    case "audio.read":
      guard let session else {
        result(Self.error("audio_not_started", "Start an audio session first."))
        return
      }
      guard !session.isLost else {
        close()
        result(Self.error("audio_device_lost", "macOS ended the recording."))
        return
      }
      result(FlutterStandardTypedData(bytes: session.read()))
    case "audio.stop":
      close()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func close() {
    generation += 1
    session?.stop()
    session = nil
  }

  private func start(_ result: @escaping FlutterResult) {
    close()
    // macOS allows recording sound together with recording the screen.
    guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
      result(Self.error("capture_access_denied", "Screen recording is not allowed."))
      return
    }
    let current = generation
    let session = AudioSession()
    session.start { [weak self] started in
      guard let self, current == self.generation else {
        session.stop()
        result(nil)
        return
      }
      guard started else {
        session.stop()
        result(Self.error("audio_failed", "macOS audio capture failed."))
        return
      }
      self.session = session
      result(nil)
    }
  }

  private static func error(_ code: String, _ message: String) -> FlutterError {
    FlutterError(code: code, message: message, details: nil)
  }
}
