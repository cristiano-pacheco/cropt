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

  /// The smallest rectangle around everything on the paper, or `.null` when it is blank.
  func inkArea() async throws -> CGRect {
    var area = CGRect.null
    for (row, pixels) in try await export().enumerated() {
      for (column, pixel) in pixels.enumerated() where pixel != Self.paper {
        area = area.union(CGRect(x: column, y: row, width: 1, height: 1))
      }
    }
    return area
  }
}
