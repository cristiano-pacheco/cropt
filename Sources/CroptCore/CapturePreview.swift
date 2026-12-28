import CoreGraphics

extension Capture {
  /// Draws a copy of what the Thumbnail shows that fits in `limit` pixels, away from the main
  /// thread. A small Capture keeps its size.
  ///
  /// It is a new image, so it does not keep the image of the whole display in memory.
  @concurrent
  func preview(fitting limit: CGSize) async -> CGImage? {
    let picture = ThumbnailPicture(
      of: CGSize(
        width: CGFloat(image.width) / pixelsPerPoint, height: CGFloat(image.height) / pixelsPerPoint
      ))
    let all = CGRect(x: 0, y: 0, width: image.width, height: image.height)
    return image.cropping(to: picture.pixels(in: all))?.redrawn(
      fitting: limit, in: CGColorSpace.sRGB)
  }
}
