import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The still image produced by one use of a Capture Mode, before any editing.
struct Capture: Sendable {
  let image: CGImage
  /// How many pixels fit in one point of the display it came from.
  let scale: CGFloat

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
    self.scale = scale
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
}
