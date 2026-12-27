import CoreGraphics
import Foundation

/// Turns images into pixels and back for a Redaction.
///
/// Core Graphics works on raw memory, so every `unsafe` call for a Redaction is here.
enum RedactionBitmap {
  /// Draws `image` in sRGB, on white where it is transparent. Each number is one pixel, with red,
  /// green and blue in its lower 24 bits. Returns `nil` when macOS cannot draw the image.
  static func pixels(of image: CGImage) -> [UInt32]? {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
    let area = CGRect(x: 0, y: 0, width: image.width, height: image.height)
    var pixels = [UInt32](repeating: 0, count: image.width * image.height)
    // The canvas writes straight into `pixels`, and does not outlive this closure.
    let isDrawn = unsafe pixels.withUnsafeMutableBytes { bytes in
      guard
        let canvas = unsafe CGContext(
          data: bytes.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
          bytesPerRow: image.width * 4, space: space,
          bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
            | CGBitmapInfo.byteOrder32Little.rawValue)
      else { return false }
      canvas.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
      canvas.fill(area)
      canvas.interpolationQuality = .none
      canvas.draw(image, in: area)
      return true
    }
    return isDrawn ? pixels : nil
  }

  /// Makes an opaque sRGB image from `colors`, in rows from the top.
  static func image(of colors: [RedactionColors.Color], width: Int, height: Int) -> CGImage? {
    var bytes = Data(capacity: colors.count * 4)
    let black = RedactionColors.Color(repeating: 0)
    let white = RedactionColors.Color(repeating: 255)
    for color in colors {
      let whole = SIMD3<UInt8>(
        color.clamped(lowerBound: black, upperBound: white), rounding: .toNearestOrEven)
      bytes.append(contentsOf: [whole.x, whole.y, whole.z, 255])
    }
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let provider = CGDataProvider(data: bytes as CFData)
    else { return nil }
    return unsafe CGImage(
      width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
      space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
      provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
  }
}
