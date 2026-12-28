import Cocoa
import CoreImage

struct StreamCaption {
  var text: String
  /// In pixels of the translated frame.
  var box: CGRect
}

struct StreamCaptions {
  var frameSize: CGSize
  var items: [StreamCaption]
}

/// Fits a captured frame into the broadcast picture and draws the translations
/// over their original text.
final class StreamCompositor {
  private static let minFontSize: CGFloat = 12
  private static let boxPadding: CGFloat = 3
  /// A window can be captured with a few pixels more or less than before.
  private static let maxMissing: CGFloat = 64
  private static let previewWidth: CGFloat = 640

  private let size: CGSize
  private let pool: CVPixelBufferPool
  // Colors pass through unchanged. The encoder describes them as BT.709.
  private let context = CIContext(options: [
    .workingColorSpace: NSNull(), .outputColorSpace: NSNull(), .cacheIntermediates: false,
  ])
  private var captions: StreamCaptions?
  private var captionLayer: CIImage?
  /// Where the captions were last drawn, and at which scale.
  private var captionPlace: (target: CGRect, area: CGSize)?

  init(width: Int, height: Int) throws {
    size = CGSize(width: width, height: height)
    let attributes: [CFString: Any] = [
      kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey: width, kCVPixelBufferHeightKey: height,
      kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
      kCVPixelBufferMetalCompatibilityKey: true,
    ]
    var pool: CVPixelBufferPool?
    CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
    guard let pool else { throw StreamError(code: "stream_failed") }
    self.pool = pool
  }

  func setCaptions(_ captions: StreamCaptions) {
    self.captions = captions.items.isEmpty ? nil : captions
    captionLayer = nil
    captionPlace = nil
  }

  /// The broadcast picture for `frame`, or a black one without it. The encoder may
  /// still use earlier pictures, so each one is new.
  func compose(_ frame: CVPixelBuffer?) throws -> CVPixelBuffer {
    var buffer: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
    guard let buffer else { throw StreamError(code: "stream_failed") }
    let bounds = CGRect(origin: .zero, size: size)
    var picture = CIImage(color: .black).cropped(to: bounds)
    if let frame {
      let source = CIImage(cvPixelBuffer: frame, options: [.colorSpace: NSNull()])
      let area = source.extent.size
      let scale = min(size.width / area.width, size.height / area.height)
      let target = CGRect(
        x: ((size.width - area.width * scale) / 2).rounded(),
        y: ((size.height - area.height * scale) / 2).rounded(),
        width: area.width * scale, height: area.height * scale)
      let place = CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: target.minX, ty: target.minY)
      // Without a border the edges would fade into the black around them.
      picture = source.clampedToExtent()
        .transformed(by: place, highQualityDownsample: scale < 1)
        .cropped(to: target.intersection(bounds)).composited(over: picture)
      updateCaptions(target: target, area: area, scale: scale)
      if let captionLayer { picture = captionLayer.composited(over: picture) }
    }
    context.render(picture, to: buffer, bounds: bounds, colorSpace: nil)
    return buffer
  }

  /// A small JPEG of a composed picture.
  func preview(of picture: CVPixelBuffer) -> Data? {
    let scale = Self.previewWidth / size.width
    let image = CIImage(cvPixelBuffer: picture, options: [.colorSpace: NSNull()])
      .transformed(by: CGAffineTransform(scaleX: scale, y: scale), highQualityDownsample: true)
    let bounds = CGRect(
      x: 0, y: 0, width: Self.previewWidth, height: (size.height * scale).rounded(.down))
    return context.createCGImage(
      image, from: bounds, format: .BGRA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)
    ).flatMap(CapturedPixels.encode)
  }

  // MARK: Captions

  private func updateCaptions(target: CGRect, area: CGSize, scale: CGFloat) {
    guard let captions else { return }
    if let captionPlace, captionPlace.target == target, captionPlace.area == area { return }
    captionPlace = (target, area)
    // After a resize the last translation is still for the previous size.
    func ratio(_ now: CGFloat, _ before: CGFloat) -> CGFloat {
      abs(now - before) <= Self.maxMissing ? 1 : now / before
    }
    captionLayer = draw(
      captions.items, in: target,
      scaleX: scale * ratio(area.width, captions.frameSize.width),
      scaleY: scale * ratio(area.height, captions.frameSize.height))
  }

  private func draw(
    _ items: [StreamCaption], in target: CGRect, scaleX: CGFloat, scaleY: CGFloat
  ) -> CIImage? {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
        data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
        bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.translateBy(x: 0, y: size.height)
    context.scaleBy(x: 1, y: -1)
    // Colored edges of letters would be visible in a video.
    context.setShouldSmoothFonts(false)
    // Temporary style until the caption design is decided.
    context.setFillColor(
      NSColor(srgbRed: 24 / 255, green: 28 / 255, blue: 36 / 255, alpha: 0.92).cgColor)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    defer { NSGraphicsContext.restoreGraphicsState() }
    for item in items {
      let box = CGSize(
        width: max(item.box.width * scaleX, Self.minFontSize),
        height: max(item.box.height * scaleY, Self.minFontSize))
      let (font, text) = Self.fit(item.text, in: box)
      let width = max(box.width, text.width) + 2 * Self.boxPadding
      let height = max(box.height, text.height) + 2 * Self.boxPadding
      let left = min(
        max(target.minX + item.box.minX * scaleX - Self.boxPadding, target.minX),
        max(target.minX, target.maxX - width))
      let top = min(
        max(target.minY + item.box.minY * scaleY - Self.boxPadding, target.minY),
        max(target.minY, target.maxY - height))
      context.fill(CGRect(x: left, y: top, width: width, height: height))
      (item.text as NSString).draw(
        with: CGRect(
          x: left + Self.boxPadding, y: top + (height - text.height) / 2,
          width: width - 2 * Self.boxPadding, height: text.height),
        options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: Self.attributes(font))
    }
    return context.makeImage().map { CIImage(cgImage: $0, options: [.colorSpace: NSNull()]) }
  }

  /// The largest size whose lines still fit into the original text's box.
  private static func fit(_ text: String, in box: CGSize) -> (size: CGFloat, text: CGSize) {
    var low = minFontSize
    var high = max(box.height, minFontSize)
    for _ in 0..<7 {
      let size = (low + high) / 2
      let measured = measure(text, size: size, width: box.width)
      if measured.height <= box.height * 1.15 && measured.width <= box.width {
        low = size
      } else {
        high = size
      }
    }
    return (low, measure(text, size: low, width: box.width))
  }

  private static func measure(_ text: String, size: CGFloat, width: CGFloat) -> CGSize {
    let measured = (text as NSString).boundingRect(
      with: CGSize(width: width, height: .greatestFiniteMagnitude),
      options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes(size))
    return CGSize(width: measured.width.rounded(.up), height: measured.height.rounded(.up))
  }

  private static func attributes(_ size: CGFloat) -> [NSAttributedString.Key: Any] {
    [.font: NSFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: NSColor.white]
  }
}
