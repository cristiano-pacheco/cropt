import CoreGraphics

extension CGContext {
  /// An empty drawing area with 8 bits for each colour, or `nil` when macOS cannot make one.
  /// `layout` is a `CGImageAlphaInfo` or `CGBitmapInfo` value.
  ///
  /// This is safe, because Core Graphics makes and frees the memory. Code that brings its own
  /// memory is in `ScrollBitmap` and `RedactionBitmap`.
  static func canvas(
    width: Int, height: Int, in colorSpace: CGColorSpace, layout: UInt32
  ) -> CGContext? {
    unsafe CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
      space: colorSpace, bitmapInfo: layout)
  }
}

extension CGImage {
  /// Draws a new image of `width` x `height` pixels with standard colours. Colours look the same.
  ///
  /// `colorSpace` is one of the names in `CGColorSpace`, such as `CGColorSpace.sRGB`.
  func redrawn(width: Int, height: Int, in colorSpace: CFString) -> CGImage? {
    guard let colorSpace = CGColorSpace(name: colorSpace) else { return nil }
    return redrawn(on: makeCanvas(width: width, height: height, in: colorSpace))
  }

  /// Draws a new image of `width` x `height` pixels with the same colours.
  func redrawn(width: Int, height: Int) -> CGImage? {
    redrawn(on: makeCanvas(width: width, height: height))
  }

  /// An empty drawing area with the colours of this image, which can be transparent if the image
  /// can.
  func makeCanvas(width: Int, height: Int) -> CGContext? {
    // Few colour spaces can be drawn in. The others, such as that of a grey image, fit in sRGB.
    if let colorSpace, colorSpace.model == .rgb, colorSpace.supportsOutput {
      return makeCanvas(width: width, height: height, in: colorSpace)
    }
    return CGColorSpace(name: CGColorSpace.sRGB).flatMap {
      makeCanvas(width: width, height: height, in: $0)
    }
  }

  /// The same, with the colours of `colorSpace`.
  func makeCanvas(width: Int, height: Int, in colorSpace: CGColorSpace) -> CGContext? {
    let isOpaque = [.none, .noneSkipFirst, .noneSkipLast].contains(alphaInfo)
    let alpha: CGImageAlphaInfo = isOpaque ? .noneSkipLast : .premultipliedLast
    return .canvas(width: width, height: height, in: colorSpace, layout: alpha.rawValue)
  }

  private func redrawn(on canvas: CGContext?) -> CGImage? {
    guard let canvas else { return nil }
    canvas.interpolationQuality = .high
    canvas.draw(self, in: CGRect(x: 0, y: 0, width: canvas.width, height: canvas.height))
    return canvas.makeImage()
  }

  /// The same, made smaller with the same proportions when it is larger than `limit` pixels.
  func redrawn(fitting limit: CGSize, in colorSpace: CFString) -> CGImage? {
    let scale = min(1, limit.width / CGFloat(width), limit.height / CGFloat(height))
    let size = scaledSize(by: scale)
    return redrawn(width: size.width, height: size.height, in: colorSpace)
  }

  /// The size in whole pixels after scaling. A very long and thin image still needs at least one
  /// pixel each way.
  func scaledSize(by scale: CGFloat) -> (width: Int, height: Int) {
    (
      width: max(1, Int((CGFloat(width) * scale).rounded())),
      height: max(1, Int((CGFloat(height) * scale).rounded()))
    )
  }
}
