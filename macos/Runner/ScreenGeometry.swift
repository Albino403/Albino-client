import CoreGraphics
import Foundation

/// A window of any program, as the window server describes it.
struct WindowInfo {
  let id: CGWindowID
  let ownerPid: pid_t
  let ownerName: String
  /// Empty without the screen recording permission.
  let title: String
  let layer: Int
  let alpha: Double
  /// In points. The origin is the top left corner of the main display.
  let bounds: CGRect
  /// False while the window is minimized, hidden or on another space.
  let isOnScreen: Bool
  /// Whether the window forbids being captured.
  let isProtected: Bool

  init?(_ info: [String: Any]) {
    guard let id = info[kCGWindowNumber as String] as? NSNumber,
      let pid = info[kCGWindowOwnerPID as String] as? NSNumber,
      let box = info[kCGWindowBounds as String] as? [String: Any],
      let bounds = CGRect(dictionaryRepresentation: box as CFDictionary)
    else { return nil }
    self.id = id.uint32Value
    ownerPid = pid.int32Value
    ownerName = info[kCGWindowOwnerName as String] as? String ?? ""
    title = info[kCGWindowName as String] as? String ?? ""
    layer = info[kCGWindowLayer as String] as? Int ?? 0
    alpha = info[kCGWindowAlpha as String] as? Double ?? 1
    self.bounds = bounds
    isOnScreen = info[kCGWindowIsOnscreen as String] as? Bool ?? false
    isProtected = info[kCGWindowSharingState as String] as? Int == 0
  }

  /// Nil once the window was closed.
  static func find(_ id: CGWindowID) -> WindowInfo? {
    list([.optionIncludingWindow], relativeTo: id).first { $0.id == id }
  }

  /// Windows on the screen, front to back.
  static func onScreen() -> [WindowInfo] {
    list([.optionOnScreenOnly, .excludeDesktopElements], relativeTo: kCGNullWindowID)
  }

  private static func list(_ options: CGWindowListOption, relativeTo id: CGWindowID)
    -> [WindowInfo]
  {
    let list = CGWindowListCopyWindowInfo(options, id) as? [[String: Any]] ?? []
    return list.compactMap(WindowInfo.init)
  }
}

struct DisplayInfo {
  let id: CGDirectDisplayID
  /// In points. The origin is the top left corner of the main display.
  let bounds: CGRect
  /// Pixels per point.
  let scale: CGFloat

  static func all() -> [DisplayInfo] {
    var ids = [CGDirectDisplayID](repeating: 0, count: 32)
    var count: UInt32 = 0
    // Also contains displays that sleep, which are not active.
    guard CGGetOnlineDisplayList(32, &ids, &count) == .success else { return [] }
    return ids.prefix(Int(count)).filter(isConnected).map { id in
      let mode = CGDisplayCopyDisplayMode(id)
      let scale = mode.map { CGFloat($0.pixelWidth) / CGFloat(max($0.width, 1)) } ?? 1
      return DisplayInfo(id: id, bounds: CGDisplayBounds(id), scale: max(scale, 1))
    }
  }

  /// Stays true while the display sleeps. Mirrors show what another one shows.
  static func isConnected(_ id: CGDirectDisplayID) -> Bool {
    CGDisplayIsOnline(id) != 0 && CGDisplayMirrorsDisplay(id) == kCGNullDirectDisplay
  }

  /// The display that shows most of `rect`.
  static func showing(_ rect: CGRect, among displays: [DisplayInfo]) -> DisplayInfo? {
    func area(_ display: DisplayInfo) -> CGFloat {
      let common = display.bounds.intersection(rect)
      return common.isNull ? 0 : common.width * common.height
    }
    return displays.max { area($0) < area($1) }
  }
}

/// Identifies a window or a display toward Dart.
enum CaptureTargetID: Equatable {
  case window(CGWindowID)
  case monitor(CGDirectDisplayID)

  /// Window and display numbers can be equal, but Dart compares handles only.
  private static let monitorFlag = 1 << 32

  init?(kind: String?, handle: Int?) {
    guard let handle, handle > 0 else { return nil }
    switch kind {
    case "window":
      guard let id = CGWindowID(exactly: handle) else { return nil }
      self = .window(id)
    case "monitor":
      guard handle & Self.monitorFlag != 0,
        let id = CGDirectDisplayID(exactly: handle ^ Self.monitorFlag)
      else { return nil }
      self = .monitor(id)
    default:
      return nil
    }
  }

  var handle: Int {
    switch self {
    case .window(let id): return Int(id)
    case .monitor(let id): return Int(id) | Self.monitorFlag
    }
  }
}

enum ScreenGeometry {
  /// `rect` in the pixels of the display that shows it.
  ///
  /// Dart compares positions on one display in captured pixels. Displays can
  /// have different scales, so their origins are spread by the largest one,
  /// which keeps them from overlapping.
  static func pixels(_ rect: CGRect, on display: DisplayInfo?, among displays: [DisplayInfo])
    -> CGRect
  {
    guard let display else { return rect }
    let spread = displays.map(\.scale).max() ?? 1
    let origin = display.bounds.origin
    return CGRect(
      x: (origin.x * spread + (rect.minX - origin.x) * display.scale).rounded(),
      y: (origin.y * spread + (rect.minY - origin.y) * display.scale).rounded(),
      width: (rect.width * display.scale).rounded(),
      height: (rect.height * display.scale).rounded())
  }

  static func map(_ rect: CGRect) -> [String: Any] {
    [
      "x": Int(rect.minX), "y": Int(rect.minY),
      "width": Int(rect.width), "height": Int(rect.height),
    ]
  }

  static func dpi(_ display: DisplayInfo?) -> Int { Int(96 * (display?.scale ?? 1)) }
}
