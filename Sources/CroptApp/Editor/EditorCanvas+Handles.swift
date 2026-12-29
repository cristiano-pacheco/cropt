import AppKit
import CroptCore

/// What marks the selected Annotation. It is never part of the Export.
extension EditorCanvas {
  func drawOverlay() {
    if editor.tool == .crop {
      drawCrop()
    } else if let annotation = editor.selectedAnnotation {
      SelectionMarks(annotation: annotation, isTyping: editor.isTyping, place: imageToView).draw()
    }
  }
}

/// Lies over the image, for what is not part of it.
final class EditorOverlay: NSView {
  var drawContent: () -> Void = {}

  // The same coordinates as the canvas below it.
  override var isFlipped: Bool { true }
  // The canvas handles the pointer.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func draw(_ dirtyRect: NSRect) {
    drawContent()
  }
}
