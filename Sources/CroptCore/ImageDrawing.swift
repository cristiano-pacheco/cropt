import CoreGraphics

extension CGImage {
  /// Draws a new image of `width` x `height` pixels with standard colours. Colours look the same.
  ///
  /// `colorSpace` is one of the names in `CGColorSpace`, such as `CGColorSpace.sRGB`.
  func redrawn(width: Int, height: Int, in colorSpace: CFString) -> CGImage? {
    let isOpaque = [.none, .noneSkipFirst, .noneSkipLast].contains(alphaInfo)
    let alpha: CGImageAlphaInfo = isOpaque ? .noneSkipLast : .premultipliedLast
    guard
      let colorSpace = CGColorSpace(name: colorSpace),
      let canvas = unsafe CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace, bitmapInfo: alpha.rawValue)
    else { return nil }
    canvas.interpolationQuality = .high
    canvas.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
    return canvas.makeImage()
  }
}
