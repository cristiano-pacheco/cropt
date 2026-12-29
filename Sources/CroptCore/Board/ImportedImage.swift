import CoreGraphics
import Foundation
import ImageIO

/// An image that comes from outside Cropt, with only its pixels and its size on screen.
struct ImportedImage: Sendable {
  let levels: ImageLevels
  let pixelsPerPoint: CGFloat

  /// Reads a whole file, away from the main thread because large images take a while. Returns `nil`
  /// when macOS cannot read an image in it.
  ///
  /// The pixels are a copy, turned the way the file says. An animated file gives its first frame.
  @concurrent
  init?(decoding data: Data) async {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = facts[kCGImagePropertyPixelWidth] as? Int,
      let height = facts[kCGImagePropertyPixelHeight] as? Int
    else { return nil }
    // Only this function of macOS turns the image. It gives all pixels when the limit is its size.
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: max(width, height),
    ]
    guard let turned = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
      let levels = await ImageLevels(of: turned)
    else { return nil }
    self.levels = levels
    pixelsPerPoint = Self.pixelsPerPoint(for: facts[kCGImagePropertyDPIWidth] as? Double)
  }

  /// macOS counts 72 pixels per inch for one pixel per point. A file that says nothing, or what no
  /// display or scanner has, counts as that too.
  private static func pixelsPerPoint(for pixelsPerInch: Double?) -> CGFloat {
    guard let pixelsPerInch, (72...2400).contains(pixelsPerInch) else { return 1 }
    let exact = pixelsPerInch / 72
    // A PNG counts per metre in whole numbers, so 144 comes back as 143.99.
    return abs(exact - exact.rounded()) < 0.01 ? exact.rounded() : exact
  }
}
