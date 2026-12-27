import CoreGraphics
import CroptCore
import Testing

/// An Editor on a plain light image, for tests that look at what was written on it.
///
/// Fonts differ between versions of macOS. So these tests never expect exact pixels: they look at
/// where something is, or compare two Exports made on the same Mac.
@MainActor
struct WritingDesk {
  static let paper = KnownImage.Pixel(red: 230, green: 230, blue: 230)

  let cropt: InMemoryCropt
  let editor: Editor

  init(
    width: Int = 200, height: Int = 160, saveFolders: InMemorySaveFolders = InMemorySaveFolders()
  ) async throws {
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let image = try KnownImage.make(
      width: width, height: height,
      filledWith: CGColor(srgbRed: 230 / 255, green: 230 / 255, blue: 230 / 255, alpha: 1),
      in: space)
    cropt = InMemoryCropt(screen: InMemoryScreen(images: [1: image]), saveFolders: saveFolders)
    let size = CGSize(width: width, height: height)
    await cropt.capture(
      CGRect(origin: .zero, size: size), on: Display(id: 1, size: size, scale: 1))
    editor = try await cropt.editNewestThumbnail()
  }

  func click(_ x: CGFloat, _ y: CGFloat) {
    editor.drag(from: CGPoint(x: x, y: y), to: CGPoint(x: x, y: y))
  }

  func export() async throws -> [[KnownImage.Pixel]] {
    await cropt.controller.perform(.copy, in: editor)
    return try KnownImage.rows(of: KnownImage.decode(try #require(cropt.clipboard.png)))
  }

  /// Draws the Editor as its window does, at `zoom` screen pixels per image pixel.
  func windowImage(zoom: CGFloat = 1) throws -> CGImage {
    let area = editor.shownArea
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = unsafe CGContext(
      data: nil, width: Int(area.width * zoom), height: Int(area.height * zoom),
      bitsPerComponent: 8, bytesPerRow: 0, space: space,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    let canvas = try #require(context)
    canvas.translateBy(x: 0, y: area.height * zoom)
    canvas.scaleBy(x: zoom, y: -zoom)
    canvas.translateBy(x: -area.minX, y: -area.minY)
    editor.renderer.draw(editor.content, showing: area, in: canvas)
    return try #require(canvas.makeImage())
  }

  /// The smallest rectangle around everything on the paper, or `.null` when it is blank.
  func inkArea() async throws -> CGRect {
    Self.inkArea(in: try await export())
  }

  /// The same, in an image with these pixels.
  static func inkArea(in rows: [[KnownImage.Pixel]]) -> CGRect {
    var area = CGRect.null
    for (row, pixels) in rows.enumerated() {
      for (column, pixel) in pixels.enumerated() where pixel != paper {
        area = area.union(CGRect(x: column, y: row, width: 1, height: 1))
      }
    }
    return area
  }
}
