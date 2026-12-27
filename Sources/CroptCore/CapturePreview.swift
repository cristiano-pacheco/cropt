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
