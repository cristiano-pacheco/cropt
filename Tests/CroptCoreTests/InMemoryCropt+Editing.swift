import CoreGraphics
import CroptCore
import Testing

@MainActor
extension InMemoryCropt {
  /// Captures the whole display, of `width` x `height` pixels, and opens the Editor on it.
  func edit(width: Int, height: Int) async throws -> Editor {
    let size = CGSize(width: width, height: height)
    await capture(CGRect(origin: .zero, size: size), on: Display(id: 1, size: size, scale: 1))
    return try await editNewestThumbnail()
  }

  /// The pixels that Copy gives.
  func exportedRows(of editor: Editor) async throws -> [[KnownImage.Pixel]] {
    await controller.perform(.copy, in: editor)
    return try KnownImage.rows(of: KnownImage.decode(try #require(clipboard.png)))
  }
}
