import CoreMedia
import Foundation
import ScreenCaptureKit

/// Captures one window or display and keeps its newest frame in memory.
///
/// Windows are captured without the programs above them. A display is captured
/// without the windows of this app, or translations would be read back.
final class CaptureSession: NSObject, SCStreamOutput, SCStreamDelegate {
  struct Frame {
    let id: Int
    let buffer: CVPixelBuffer
  }

  let target: CaptureTargetID
  private let framesPerSecond: Int
  private let showsCursor: Bool
  private let queue = DispatchQueue(label: "albino.capture", qos: .userInitiated)
  private var stream: SCStream?
  /// Pixels of the frames that the stream was asked for. Main thread only.
  private var size = CGSize.zero

  private let lock = NSLock()
  // Guarded by `lock`.
  private var latest: Frame?
  private var frameId: Int
  private var failed = false

  init(
    target: CaptureTargetID, lastFrameId: Int, framesPerSecond: Int = 15,
    showsCursor: Bool = false
  ) {
    self.target = target
    self.framesPerSecond = framesPerSecond
    self.showsCursor = showsCursor
    frameId = lastFrameId
  }

  deinit { stream?.stopCapture(completionHandler: nil) }

  var lastFrameId: Int { lock.withLock { frameId } }

  /// Whether macOS ended the capture although the target may still exist.
  var hasFailed: Bool { lock.withLock { failed } }

  var latestFrame: Frame? { lock.withLock { latest } }

  /// Calls `completion` on the main thread with whether the capture runs.
  func start(completion: @escaping (Bool) -> Void) {
    SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: false) {
      [weak self] content, _ in
      DispatchQueue.main.async {
        guard let self, let content, let filter = self.filter(from: content) else {
          completion(false)
          return
        }
        self.open(filter, completion: completion)
      }
    }
  }

  func stop() {
    stream?.stopCapture(completionHandler: nil)
    stream = nil
    lock.withLock { latest = nil }
  }

  /// Follows a target that changed its size. Until macOS delivers a frame of the
  /// new size, frames of the old one are not shown.
  func updateSize() {
    guard let stream, let wanted = Self.pixelSize(of: target), wanted != size else { return }
    size = wanted
    lock.withLock { latest = nil }
    stream.updateConfiguration(configuration(), completionHandler: nil)
  }

  static func pixelSize(of target: CaptureTargetID) -> CGSize? {
    let displays = DisplayInfo.all()
    let bounds: CGRect
    let display: DisplayInfo?
    switch target {
    case .window(let id):
      guard let window = WindowInfo.find(id) else { return nil }
      bounds = window.bounds
      display = DisplayInfo.showing(bounds, among: displays)
    case .monitor(let id):
      display = displays.first { $0.id == id }
      guard let display else { return nil }
      bounds = display.bounds
    }
    let pixels = ScreenGeometry.pixels(bounds, on: display, among: displays)
    return pixels.width >= 1 && pixels.height >= 1 ? pixels.size : nil
  }

  private func filter(from content: SCShareableContent) -> SCContentFilter? {
    switch target {
    case .window(let id):
      return content.windows.first { $0.windowID == id }
        .map(SCContentFilter.init(desktopIndependentWindow:))
    case .monitor(let id):
      guard let display = content.displays.first(where: { $0.displayID == id }),
        let own = content.applications.first(where: { $0.processID == getpid() })
      else { return nil }
      return SCContentFilter(
        display: display, excludingApplications: [own], exceptingWindows: [])
    }
  }

  private func open(_ filter: SCContentFilter, completion: @escaping (Bool) -> Void) {
    guard let size = Self.pixelSize(of: target) else {
      completion(false)
      return
    }
    self.size = size
    let stream = SCStream(filter: filter, configuration: configuration(), delegate: self)
    do {
      try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
    } catch {
      completion(false)
      return
    }
    self.stream = stream
    stream.startCapture { error in
      DispatchQueue.main.async { completion(error == nil) }
    }
  }

  private func configuration() -> SCStreamConfiguration {
    let configuration = SCStreamConfiguration()
    configuration.width = Int(size.width)
    configuration.height = Int(size.height)
    configuration.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(framesPerSecond))
    configuration.pixelFormat = kCVPixelFormatType_32BGRA
    configuration.colorSpaceName = CGColorSpace.sRGB
    // The mouse pointer would hide text.
    configuration.showsCursor = showsCursor
    // One buffer is kept as the newest frame.
    configuration.queueDepth = 4
    if #available(macOS 14.0, *) { configuration.ignoreShadowsSingleWindow = true }
    return configuration
  }

  func stream(
    _ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType
  ) {
    guard type == .screen, let buffer = sample.imageBuffer,
      let attachments = CMSampleBufferGetSampleAttachmentsArray(
        sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
      let status = attachments.first?[.status] as? Int,
      SCFrameStatus(rawValue: status) == .complete
    else { return }
    lock.withLock {
      frameId += 1
      latest = Frame(id: frameId, buffer: buffer)
    }
  }

  func stream(_ stream: SCStream, didStopWithError error: Error) {
    lock.withLock { failed = true }
  }
}
