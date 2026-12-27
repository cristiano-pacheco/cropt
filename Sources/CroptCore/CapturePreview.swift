import CoreGraphics

extension Capture {
  /// Draws a copy that fits in `limit` pixels, away from the main thread. A small Capture keeps its
  /// size.
  ///
  /// It is a new image, so it does not keep the image of the whole display in memory.
  @concurrent
  func preview(fitting limit: CGSize) async -> CGImage? {
    image.redrawn(fitting: limit, in: CGColorSpace.sRGB)
  }
}
