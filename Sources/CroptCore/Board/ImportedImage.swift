import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// An image on its way to the Board, with only its pixels and its size on screen.
struct ImportedImage: Sendable {
  let levels: ImageLevels
  let pixelsPerPoint: CGFloat

  /// Reads a whole file, away from the main thread because large images take a while. Returns `nil`
  /// when macOS cannot read an image in it, or when a part of the image is missing.
  ///
  /// The pixels are a copy, turned the way the file says. An animated file gives its first frame.
  @concurrent
  init?(decoding data: Data) async {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = facts[kCGImagePropertyPixelWidth] as? Int,
      let height = facts[kCGImagePropertyPixelHeight] as? Int,
      Self.isWhole(source, data)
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

  /// Draws a Capture as edited so far, away from the main thread. Only the flat result goes on, so
  /// the Board has nothing of what a Redaction hides or a crop removes. Returns `nil` when there is
  /// not enough memory.
  @concurrent
  init?(flattening capture: CurrentImage) async {
    let (image, info) =
      switch capture {
      case .ready(let export): (export.image(), export.info)
      case .snapshot(let snapshot): (snapshot.image.flatImage(), snapshot.info)
      }
    guard let image, let levels = await ImageLevels(of: image) else { return nil }
    self.levels = levels
    pixelsPerPoint = info.pixelsPerPoint
  }

  /// Whether no pixels are missing, as in a download that stopped. The function that turns the image
  /// fills them in without a word, so this decodes it once more.
  private static func isWhole(_ source: CGImageSource, _ data: Data) -> Bool {
    // For PNG, macOS never says so. Its last part is always the one called IEND.
    if CGImageSourceGetType(source) as String? == UTType.png.identifier {
      return data.range(of: Data("IEND".utf8), options: .backwards) != nil
    }
    let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
    // A HEIC that was cut off gives an image without pixels, and a JPEG changes the status, but only
    // after it was decoded.
    guard let image = CGImageSourceCreateImageAtIndex(source, 0, options),
      image.dataProvider?.data != nil
    else { return false }
    return CGImageSourceGetStatusAtIndex(source, 0) != .statusUnexpectedEOF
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
