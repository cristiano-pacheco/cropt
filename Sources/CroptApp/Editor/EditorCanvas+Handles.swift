import AppKit
import CroptCore

/// What marks the selected Annotation. It is never part of the Export.
extension EditorCanvas {
  private static let handleSize: CGFloat = 9

  func drawOverlay() {
    if editor.tool == .crop {
      drawCrop()
    } else if let annotation = editor.selectedAnnotation {
      if let frame = annotation.selectionFrame {
        drawFrame(viewRect(of: frame).insetBy(dx: -3, dy: -3))  // Beside it, not over it.
      }
      // While typing, the pointer places the insertion point.
      guard !editor.isTyping else { return }
      for handle in annotation.handles { drawHandle(at: handle.position) }
    }
  }

  /// White with a dark edge, so it is visible on any image. `rect` is in this view.
  func drawFrame(_ rect: CGRect) {
    for (color, width) in [(NSColor.black, 3), (NSColor.white, 1)] as [(NSColor, CGFloat)] {
      let border = NSBezierPath(rect: rect)
      border.lineWidth = width
      color.setStroke()
      border.stroke()
    }
  }

  /// `position` is on the image.
  func drawHandle(at position: CGPoint) {
    let square = NSBezierPath(
      rect: CGRect(origin: viewPoint(of: position), size: .zero)
        .insetBy(dx: -Self.handleSize / 2, dy: -Self.handleSize / 2))
    NSColor.white.setFill()
    square.fill()
    NSColor.black.setStroke()
    square.stroke()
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
