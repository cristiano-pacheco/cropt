import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The still image produced by one use of a Capture Mode, before any editing.
struct Capture: Sendable {
  let image: CGImage

  /// Cuts the selected area out of an image of the whole display.
  ///
  /// Returns `nil` when the area is outside the image.
  init?(of selection: AreaSelection, in displayImage: CGImage) {
    // The image decides the scale, so the cut is right even if macOS reported another one.
    let scale = CGFloat(displayImage.width) / selection.display.size.width
    let rect = selection.rect
    let left = (rect.minX * scale).rounded()
    let top = (rect.minY * scale).rounded()
    let pixels = CGRect(
      x: left, y: top,
      width: (rect.maxX * scale).rounded() - left, height: (rect.maxY * scale).rounded() - top)
    guard let image = displayImage.cropping(to: pixels) else { return nil }
    self.image = image
  }

  /// Turns the image into a PNG file, away from the main thread because large images take a while.
  @concurrent
  func pngData() async -> Data? {
    let data = NSMutableData()
    let type = UTType.png.identifier as CFString
    guard let destination = CGImageDestinationCreateWithData(data, type, 1, nil) else { return nil }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { return nil }
    return data as Data
  }

  /// Draws a copy that fits in `limit` pixels, away from the main thread. A small Capture keeps its
  /// size.
  ///
  /// It is a new image, so it does not keep the image of the whole display in memory.
  @concurrent
  func preview(fitting limit: CGSize) async -> CGImage? {
    let scale = min(
      1, limit.width / CGFloat(image.width), limit.height / CGFloat(image.height))
    // A very long and thin Capture still needs at least one pixel each way.
    let width = max(1, Int((CGFloat(image.width) * scale).rounded()))
    let height = max(1, Int((CGFloat(image.height) * scale).rounded()))
    guard
      let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
      let canvas = unsafe CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    canvas.interpolationQuality = .high
    canvas.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return canvas.makeImage()
  }
}
