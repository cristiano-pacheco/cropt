import CoreGraphics
import CroptCore
import Testing

extension Editor {
  /// Draws what the Editor shows as its window does, at `zoom` screen pixels per image pixel.
  /// `part` is the visible part, in image pixels.
  func windowImage(
    zoom: CGFloat = 1, part: CGRect? = nil
  ) throws -> CGImage {
    let part = part ?? shownArea
    let size = CGSize(width: part.width * zoom, height: part.height * zoom)
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = unsafe CGContext(
      data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
      bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    let canvas = try #require(context)
    canvas.translateBy(x: 0, y: size.height)
    canvas.scaleBy(x: zoom, y: -zoom)
    canvas.translateBy(x: -part.minX, y: -part.minY)
    renderer.draw(content, showing: shownArea, in: canvas)
    return try #require(canvas.makeImage())
  }
}
