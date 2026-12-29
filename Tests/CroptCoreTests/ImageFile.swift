import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

/// A file with an image, as another app would write it.
struct ImageFile {
  var image: CGImage
  var type = UTType.png
  /// What the file says about the image besides its pixels.
  var properties: [CFString: Any] = [:]
  /// More images, for an animation.
  var laterImages: [CGImage] = []

  /// An image that a display with `pixelsPerPoint` showed. A file without one says nothing.
  init(
    _ image: CGImage, pixelsPerPoint: Double? = nil, orientation: Int? = nil,
    as type: UTType = .png
  ) {
    self.image = image
    self.type = type
    if let pixelsPerPoint {
      properties[kCGImagePropertyDPIWidth] = 72 * pixelsPerPoint
      properties[kCGImagePropertyDPIHeight] = 72 * pixelsPerPoint
    }
    properties[kCGImagePropertyOrientation] = orientation
  }

  func data() throws -> Data {
    let data = NSMutableData()
    let destination = try #require(
      CGImageDestinationCreateWithData(
        data, type.identifier as CFString, 1 + laterImages.count, nil))
    for image in [image] + laterImages {
      CGImageDestinationAddImage(destination, image, properties as CFDictionary)
    }
    try #require(CGImageDestinationFinalize(destination))
    return data as Data
  }
}
