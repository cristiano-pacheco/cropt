import CoreGraphics
import Foundation

/// What an Editor showed when the user asked for an Export.
struct EditorSnapshot: Sendable {
  let content: EditorContent
  let renderer: EditorRenderer
  let info: CaptureInfo
  let imageID: Export.ID
  /// Grows with each snapshot of the same Editor, so the newest is known whichever is ready first.
  let number: Int

  /// Draws and encodes the image. Returns `nil` when macOS cannot do it.
  func export() -> EditorExport? {
    guard let image = renderer.flatImage(of: content),
      let preview = image.redrawn(fitting: Thumbnail.previewLimit, in: CGColorSpace.sRGB),
      let export = Export(encoding: image, info: info, id: imageID)
    else { return nil }
    return EditorExport(
      content: content, number: number, export: export, preview: preview,
      size: CGSize(width: image.width, height: image.height))
  }

  /// The same, away from the main thread because large images take a while.
  @concurrent
  func exportInBackground() async -> EditorExport? {
    export()
  }
}

/// An Export made in an Editor, with what the Thumbnail needs to show it.
struct EditorExport: Sendable {
  let content: EditorContent
  /// See `EditorSnapshot.number`.
  var number: Int
  var export: Export
  let preview: CGImage
  /// In pixels.
  let size: CGSize
}
