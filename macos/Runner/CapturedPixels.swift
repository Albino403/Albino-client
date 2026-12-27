import CoreGraphics
import CoreVideo
import FlutterMacOS
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct PixelRegion: Equatable {
  var x: Int
  var y: Int
  var width: Int
  var height: Int

  var isEmpty: Bool { width <= 0 || height <= 0 }

  /// The part of this region inside an image of the given size.
  func clamped(width limitX: Int, height limitY: Int) -> PixelRegion {
    // Values come from outside, so adding them may overflow.
    let left = min(max(x, 0), limitX), top = min(max(y, 0), limitY)
    let right = min(max(x.addingClamped(width), left), limitX)
    let bottom = min(max(y.addingClamped(height), top), limitY)
    return PixelRegion(x: left, y: top, width: right - left, height: bottom - top)
  }
}

extension Int {
  fileprivate func addingClamped(_ other: Int) -> Int {
    let (sum, overflow) = addingReportingOverflow(other)
    return overflow ? (other > 0 ? .max : .min) : sum
  }
}

/// Borrowed BGRA pixels. Only valid while their owner keeps them.
struct CapturedPixels {
  let base: UnsafePointer<UInt8>
  let stride: Int
  let width: Int
  let height: Int

  /// Video black can be slightly above zero.
  private static let maxBlack: UInt8 = 8
  /// The rounded corners of a window are empty.
  private static let cornerSize = 64
  /// Largest gray image. Letters stay recognizable at half the size of a 1440p
  /// screen.
  private static let maxGrayWidth = 1280
  private static let maxGrayHeight = 720
  private static let jpegQuality = 0.92

  /// Locks `buffer` while `use` reads the part inside `region`.
  static func with<T>(
    _ buffer: CVPixelBuffer, region: PixelRegion, use: (CapturedPixels) -> T?
  ) -> T? {
    guard CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else { return nil }
    defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    let area = region.clamped(
      width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
    guard !area.isEmpty, let address = CVPixelBufferGetBaseAddress(buffer) else { return nil }
    let stride = CVPixelBufferGetBytesPerRow(buffer)
    let start = address.assumingMemoryBound(to: UInt8.self) + area.y * stride + area.x * 4
    return use(
      CapturedPixels(base: start, stride: stride, width: area.width, height: area.height))
  }

  /// Ignores the corners. Stops at the first visible pixel, so ordinary screens
  /// cost almost nothing.
  var isBlack: Bool {
    for y in 0..<height {
      let row = base + y * stride
      let corner = Self.cornerSize
      var x = y < corner || y + corner >= height ? corner : 0
      let end = width - x
      while x < end {
        let pixel = row + x * 4
        if pixel[0] > Self.maxBlack || pixel[1] > Self.maxBlack || pixel[2] > Self.maxBlack {
          return false
        }
        x += 1
      }
    }
    return true
  }

  /// Averages the green channel, which is close to the brightness. Nil when the
  /// region is too narrow to shrink.
  func shrinkToGray() -> [String: Any]? {
    let scale = max(
      1, (width + Self.maxGrayWidth - 1) / Self.maxGrayWidth,
      (height + Self.maxGrayHeight - 1) / Self.maxGrayHeight)
    let grayWidth = width / scale
    let grayHeight = height / scale
    guard grayWidth > 0, grayHeight > 0 else { return nil }
    var gray = Data(count: grayWidth * grayHeight)
    gray.withUnsafeMutableBytes { bytes in
      let output = bytes.bindMemory(to: UInt8.self).baseAddress!
      for y in 0..<grayHeight {
        for x in 0..<grayWidth {
          var sum = 0
          for row in 0..<scale {
            let pixel = base + (y * scale + row) * stride + x * scale * 4 + 1
            for column in 0..<scale { sum += Int(pixel[column * 4]) }
          }
          output[y * grayWidth + x] = UInt8(sum / (scale * scale))
        }
      }
    }
    return [
      "width": grayWidth, "height": grayHeight, "scale": scale,
      "pixels": FlutterStandardTypedData(bytes: gray),
    ]
  }

  func jpeg() -> Data? {
    // The last row may end before a full stride.
    let size = (height - 1) * stride + width * 4
    let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue)
      .union(.byteOrder32Little)
    guard
      let provider = CGDataProvider(data: Data(bytes: base, count: size) as CFData),
      let space = CGColorSpace(name: CGColorSpace.sRGB),
      let image = CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: stride,
        space: space, bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: false,
        intent: .defaultIntent)
    else { return nil }
    return Self.encode(image)
  }

  static func encode(_ image: CGImage) -> Data? {
    let data = NSMutableData()
    guard
      let destination = CGImageDestinationCreateWithData(
        data, UTType.jpeg.identifier as CFString, 1, nil)
    else { return nil }
    CGImageDestinationAddImage(
      destination, image, [kCGImageDestinationLossyCompressionQuality: jpegQuality] as CFDictionary)
    return CGImageDestinationFinalize(destination) ? data as Data : nil
  }
}
