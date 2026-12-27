import CoreGraphics

extension Capture {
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
    return image.redrawn(width: width, height: height, in: CGColorSpace.sRGB)
  }
}
