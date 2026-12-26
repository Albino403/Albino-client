import Cocoa

/// Keeps the newest translations and draws them over the captured picture.
///
/// Everything is measured in the pixels of the target, whose size may differ
/// from the captured frame.
final class OverlayRenderer {
  enum Update { case accepted, stale, invalid }

  struct Tilt {
    /// Degrees clockwise.
    var angle: CGFloat
    var center: CGPoint
    var size: CGSize
  }

  private struct Item {
    var text: String
    var box: CGRect
    /// Slanted text is drawn in its own box instead.
    var tilt: Tilt?
  }

  /// A translation with its place in the target.
  struct Placed {
    var text: String
    /// For slanted text the upright rectangle around it.
    var box: CGRect
    var tilt: Tilt?
    var fontSize: CGFloat
  }

  private static let maxItems = 256
  private static let maxTextBytes = 4096

  private(set) var hasFrame = false
  private var frameId = -1
  private var frameSize = CGSize.zero
  private var items: [Item] = []
  private var textScale: CGFloat = 1
  private var highContrast = false
  private var textColor = NSColor.white
  private var backgroundColor = NSColor(srgbRed: 23 / 255, green: 27 / 255, blue: 39 / 255, alpha: 1)
  private var offset = CGPoint.zero

  // MARK: State

  func setFrame(_ value: Any?) -> Update {
    guard let frame = value as? [String: Any],
      let id = frame["frameId"] as? Int, id >= 0,
      let info = frame["captureInfo"] as? [String: Any],
      let width = info["width"] as? Int, width > 0,
      let height = info["height"] as? Int, height > 0,
      let entries = frame["items"] as? [Any], entries.count <= Self.maxItems
    else { return .invalid }
    guard !hasFrame || id > frameId else { return .stale }
    let size = CGSize(width: width, height: height)
    items = entries.compactMap { Self.item($0, in: size) }
    frameSize = size
    frameId = id
    hasFrame = true
    return .accepted
  }

  func clear() {
    items = []
    // Stay with an empty frame, including before the next ID.
    hasFrame = true
    frameSize = .zero
    frameId = -1
  }

  /// Returns false and changes nothing when the arguments are invalid.
  func setStyle(_ value: Any?) -> Bool {
    guard let map = value as? [String: Any], let scale = Self.number(map["textScale"]),
      (1...2).contains(scale), let contrast = map["highContrast"] as? Bool
    else { return false }
    textScale = scale
    highContrast = contrast
    return true
  }

  var style: [String: Any] { ["textScale": Double(textScale), "highContrast": highContrast] }

  func setColors(_ value: Any?) -> Bool {
    guard let map = value as? [String: Any], let text = Self.color(map["textColor"]),
      let background = Self.color(map["backgroundColor"]),
      let opacity = Self.number(map["backgroundOpacity"]), (0...1).contains(opacity)
    else { return false }
    textColor = text
    backgroundColor = background.withAlphaComponent(opacity)
    return true
  }

  /// Moves every translation by a fraction of the target size, up to a half.
  func setOffset(_ value: Any?) -> Bool {
    guard let map = value as? [String: Any], let x = Self.number(map["x"]),
      let y = Self.number(map["y"]), abs(x) <= 0.5, abs(y) <= 0.5
    else { return false }
    offset = CGPoint(x: x, y: y)
    return true
  }

  private static func number(_ value: Any?) -> CGFloat? {
    guard let number = (value as? NSNumber)?.doubleValue, number.isFinite else { return nil }
    return CGFloat(number)
  }

  /// Reads 0xRRGGBB.
  private static func color(_ value: Any?) -> NSColor? {
    guard let value = value as? Int, (0...0xFFFFFF).contains(value) else { return nil }
    return NSColor(
      srgbRed: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255,
      blue: CGFloat(value & 0xFF) / 255, alpha: 1)
  }

  private static func item(_ value: Any, in frame: CGSize) -> Item? {
    guard let entry = value as? [String: Any],
      let text = entry["translatedText"] as? String, !text.isEmpty,
      text.utf8.count <= maxTextBytes,
      let confidence = number(entry["confidence"]), (0...1).contains(confidence),
      let box = entry["bbox"] as? [String: Any],
      let x = number(box["x"]), let y = number(box["y"]),
      let width = number(box["width"]), let height = number(box["height"]),
      width > 0, height > 0, (x + width).isFinite, (y + height).isFinite
    else { return nil }
    let visible = CGRect(x: x, y: y, width: width, height: height)
      .intersection(CGRect(origin: .zero, size: frame))
    guard !visible.isEmpty else { return nil }
    return Item(text: text, box: visible, tilt: tilt(entry["tilt"], in: frame))
  }

  /// An invalid tilt leaves the text level.
  private static func tilt(_ value: Any?, in frame: CGSize) -> Tilt? {
    let limit = 2 * (frame.width + frame.height)
    guard let map = value as? [String: Any], let angle = number(map["angle"]), angle != 0,
      abs(angle) <= 180, let x = number(map["centerX"]), let y = number(map["centerY"]),
      let width = number(map["width"]), let height = number(map["height"]),
      (0...frame.width).contains(x), (0...frame.height).contains(y),
      width > 0, width <= limit, height > 0, height <= limit
    else { return nil }
    return Tilt(
      angle: angle, center: CGPoint(x: x, y: y), size: CGSize(width: width, height: height))
  }

  // MARK: Layout

  /// Places every translation in a target of `size` pixels. `scale` is the
  /// number of pixels per point, which the readable font sizes depend on.
  func layout(in size: CGSize, scale: CGFloat) -> [Placed] {
    guard frameSize.width > 0, frameSize.height > 0, size.width > 0, size.height > 0 else {
      return []
    }
    let client = CGRect(origin: .zero, size: size)
    let sx = size.width / frameSize.width
    let sy = size.height / frameSize.height
    let fitted = items.map { item -> Placed in
      if var tilt = item.tilt {
        let average = (sx + sy) / 2
        tilt.center = CGPoint(x: tilt.center.x * sx, y: tilt.center.y * sy)
        tilt.size = CGSize(
          width: max(1, tilt.size.width * average), height: max(1, tilt.size.height * average))
        return Placed(
          text: item.text, box: Self.bounds(of: tilt), tilt: tilt,
          fontSize: Self.fit(item.text, in: tilt.size, scale: scale))
      }
      let box = CGRect(
        x: item.box.minX * sx, y: item.box.minY * sy, width: item.box.width * sx,
        height: item.box.height * sy
      ).integral.intersection(client)
      return Placed(
        text: item.text, box: box, tilt: nil,
        fontSize: Self.fit(item.text, in: box.size, scale: scale))
    }
    var placed = fitted
    // Grow every item a little per pass so that close lines, such as a menu,
    // share the space instead of the first one taking all of it.
    let passes = textScale > 1 ? 4 : 0
    for pass in 0..<passes {
      let growth = 1 + (textScale - 1) * CGFloat(pass + 1) / CGFloat(passes)
      for index in fitted.indices {
        let others = placed.indices.filter { $0 != index }.map { placed[$0].box }
        if let next = Self.enlarge(fitted[index], by: growth, in: client, avoiding: others),
          next.fontSize > placed[index].fontSize
        {
          placed[index] = next
        }
      }
    }
    return placed.map { Self.move($0, by: offset, inside: client) }
  }

  /// Largest size whose wrapped text fits the box, or the minimum size.
  private static func fit(_ text: String, in box: CGSize, scale: CGFloat) -> CGFloat {
    let smallest = 8 * scale
    var low = smallest
    var high = max(smallest, min(32 * scale, box.height)).rounded(.down)
    while low < high {
      let size = ((low + high) / 2).rounded(.up)
      if let measured = measure(text, size: size, width: box.width),
        measured.height <= box.height
      {
        low = size
      } else {
        high = size - 1
      }
    }
    return max(low, smallest)
  }

  /// A larger version of `item` around the same center, or nil without space for
  /// it. Stays inside the target and off the other boxes.
  private static func enlarge(
    _ item: Placed, by growth: CGFloat, in client: CGRect, avoiding others: [CGRect]
  ) -> Placed? {
    let base = item.tilt?.size ?? item.box.size
    let wrap = item.tilt == nil ? min(client.width, base.width * growth) : base.width * growth
    var size = (item.fontSize * growth).rounded()
    while size > item.fontSize {
      defer { size -= 1 }
      guard let measured = measure(item.text, size: size, width: wrap) else { continue }
      let grown = CGSize(
        width: max(base.width, measured.width), height: max(base.height, measured.height))
      var next = item
      next.fontSize = size
      if var tilt = item.tilt {
        tilt.size = grown
        next.tilt = tilt
        next.box = bounds(of: tilt)
        guard client.contains(next.box) else { continue }
      } else {
        guard grown.height <= client.height else { continue }
        next.box = CGRect(
          x: min(max(item.box.midX - grown.width / 2, 0), client.width - grown.width),
          y: min(max(item.box.midY - grown.height / 2, 0), client.height - grown.height),
          width: grown.width, height: grown.height)
      }
      let free = others.allSatisfy { other in
        let common = other.intersection(next.box)
        return common.isNull || common.width <= 0 || common.height <= 0
      }
      if free { return next }
    }
    return nil
  }

  /// Moves `item` but keeps it inside the target, where its text can be read.
  private static func move(_ item: Placed, by offset: CGPoint, inside client: CGRect) -> Placed {
    guard offset != .zero else { return item }
    let dx = max(min((offset.x * client.width).rounded(), client.maxX - item.box.maxX), -item.box.minX)
    let dy = max(
      min((offset.y * client.height).rounded(), client.maxY - item.box.maxY), -item.box.minY)
    var moved = item
    moved.box = item.box.offsetBy(dx: dx, dy: dy)
    moved.tilt?.center.x += dx
    moved.tilt?.center.y += dy
    return moved
  }

  /// The upright rectangle around a slanted box.
  private static func bounds(of tilt: Tilt) -> CGRect {
    let radians = tilt.angle * .pi / 180
    let cosine = abs(cos(radians))
    let sine = abs(sin(radians))
    let width = tilt.size.width * cosine + tilt.size.height * sine
    let height = tilt.size.width * sine + tilt.size.height * cosine
    return CGRect(
      x: tilt.center.x - width / 2, y: tilt.center.y - height / 2, width: width, height: height)
  }

  // MARK: Text

  private static func attributes(size: CGFloat, color: NSColor = .white)
    -> [NSAttributedString.Key: Any]
  {
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineBreakMode = .byWordWrapping
    // Korean words are not broken in the middle.
    paragraph.lineBreakStrategy = .hangulWordPriority
    return [
      .font: NSFont.systemFont(ofSize: size), .foregroundColor: color,
      .paragraphStyle: paragraph,
    ]
  }

  /// Size of `text` wrapped at `width`, or nil when a word is wider than that.
  private static func measure(_ text: String, size: CGFloat, width: CGFloat) -> CGSize? {
    let attributes = attributes(size: size)
    for word in text.split(whereSeparator: \.isWhitespace) {
      if (String(word) as NSString).size(withAttributes: attributes).width > width { return nil }
    }
    let measured = (text as NSString).boundingRect(
      with: CGSize(width: width, height: .greatestFiniteMagnitude),
      options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes)
    return CGSize(width: measured.width.rounded(.up), height: measured.height.rounded(.up))
  }

  // MARK: Drawing

  /// Draws into the current context, whose origin must be the top left corner of
  /// the target and whose unit must be one pixel.
  func draw(in size: CGSize, scale: CGFloat) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    let background = highContrast ? NSColor.black : backgroundColor
    let color = highContrast ? NSColor(srgbRed: 1, green: 229 / 255, blue: 0, alpha: 1) : textColor
    for item in layout(in: size, scale: scale) where !item.box.isEmpty {
      context.saveGState()
      var box = item.box
      if let tilt = item.tilt {
        context.translateBy(x: tilt.center.x, y: tilt.center.y)
        context.rotate(by: tilt.angle * .pi / 180)
        box = CGRect(
          x: -tilt.size.width / 2, y: -tilt.size.height / 2, width: tilt.size.width,
          height: tilt.size.height)
      }
      if highContrast {
        context.setFillColor(NSColor.white.cgColor)
        context.fill(box.insetBy(dx: -scale, dy: -scale))
      }
      context.setFillColor(background.cgColor)
      context.fill(box)
      context.clip(to: box)
      (item.text as NSString).draw(
        with: CGRect(x: box.minX, y: box.minY, width: box.width, height: .greatestFiniteMagnitude),
        options: [.usesLineFragmentOrigin, .usesFontLeading],
        attributes: Self.attributes(size: item.fontSize, color: color))
      context.restoreGState()
    }
  }
}
