import CoreGraphics
import Foundation
import ImageIO

extension CGImage {
  /// Turns the image into a file. Nothing else in Cropt does this, so this is the one place that
  /// decides what a file says besides its pixels.
  func encoded(as format: ImageFormat) -> Data? {
    guard let image = withoutDisplayProfile() else { return nil }
    let data = NSMutableData()
    let type = format.type.identifier as CFString
    guard let destination = CGImageDestinationCreateWithData(data, type, 1, nil) else { return nil }
    let options = [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary
    CGImageDestinationAddImage(destination, image, options)
    guard CGImageDestinationFinalize(destination) else { return nil }
    return data as Data
  }

  /// The profile of a display carries its name, and an iPad used as a display can be called
  /// "Ana's iPad". Standard profiles describe colours just as well and name nobody.
  private func withoutDisplayProfile() -> CGImage? {
    // Only standard colour spaces have a name here.
    guard colorSpace?.name == nil else { return self }
    // Display P3 holds every colour that a Mac's own displays can show.
    return redrawn(width: width, height: height, in: CGColorSpace.displayP3)
  }
}
