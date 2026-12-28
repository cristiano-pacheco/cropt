import CoreGraphics
import Foundation

/// What the user did to a Capture in the Editor. It opens the next Editor with the same
/// Annotations, still as objects.
struct EditedCapture: Sendable {
  let content: EditorContent
  /// The original and every version that was exported, or was about to be.
  let images: [(content: EditorContent, id: Export.ID)]
  let redactionKey: RedactionKey
}

/// What an Editor showed when the user asked for an Export.
struct EditorSnapshot: Sendable {
  let content: EditorContent
  let renderer: EditorRenderer
  let info: CaptureInfo
  let imageID: Export.ID

  /// Draws and encodes the image. Returns `nil` when macOS cannot do it.
  func export() -> Export? {
    renderer.flatImage(of: content).flatMap { Export(encoding: $0, info: info, id: imageID) }
  }

  /// The same, away from the main thread because large images take a while.
  @concurrent
  func exportInBackground() async -> Export? {
    export()
  }
}

/// The current image of a Capture. An edited one may still have to be drawn.
enum CurrentImage: Sendable {
  case ready(Export)
  case snapshot(EditorSnapshot)

  var id: Export.ID {
    switch self {
    case .ready(let export): export.id
    case .snapshot(let snapshot): snapshot.imageID
    }
  }

  /// The image to export, or `nil` when macOS cannot make it.
  func export() async -> Export? {
    switch self {
    case .ready(let export): export
    case .snapshot(let snapshot): await snapshot.exportInBackground()
    }
  }

  /// The same, here and now, for a drag that has already started.
  func exportNow() -> Export? {
    switch self {
    case .ready(let export): export
    case .snapshot(let snapshot): snapshot.export()
    }
  }
}
