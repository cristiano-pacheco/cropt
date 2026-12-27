import CoreGraphics

/// The still image produced by one use of a Capture Mode, before any editing.
struct Capture: Sendable {
  let image: CGImage
  /// How many pixels of the image fit in one point. It belongs to the image, not to the display the
  /// user chose: a window can move to another display before the image is taken.
  let pixelsPerPoint: CGFloat

  /// Wraps an image that is already complete.
  init(image: CGImage, pixelsPerPoint: CGFloat) {
    self.image = image
    self.pixelsPerPoint = pixelsPerPoint
  }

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
    self.init(image: image, pixelsPerPoint: scale)
  }
}
