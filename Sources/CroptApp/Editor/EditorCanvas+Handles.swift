import AppKit
import CroptCore

/// What marks the selected Annotation. It is never part of the Export.
extension EditorCanvas {
  func drawOverlay() {
    if editor.tool == .crop {
      drawCrop()
    } else if let annotation = editor.selectedAnnotation {
      if let frame = annotation.selectionFrame {
        if editor.isTyping {
          // Around the label, whose corners are round too.
          drawFrame(viewRect(of: frame).insetBy(dx: -2.5, dy: -2.5), radius: 7)
        } else {
          drawFrame(viewRect(of: frame))
        }
      }
      // While typing, the pointer places the insertion point.
      guard !editor.isTyping else { return }
      for handle in annotation.handles(tolerance: toleranceInPixels) {
        switch handle.kind {
        case .box: drawDisc(at: handle.position, diameter: 10)
        case .point: drawRing(at: handle.position)
        case .middle: drawDisc(at: handle.position, diameter: 11)
        }
      }
    }
  }

  /// The edge of a box. `rect` is in this view. White beside the line keeps it visible on any image.
  private func drawFrame(_ rect: CGRect, radius: CGFloat = 0) {
    let border = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    NSColor.white.withAlphaComponent(0.8).setStroke()
    border.lineWidth = 2
    border.stroke()
    DesignColor.accent.nsColor.setStroke()
    border.lineWidth = 1
    border.stroke()
  }

  /// The end of a line, which shows through. `position` is on the image.
  private func drawRing(at position: CGPoint) {
    let ring = circle(at: position, diameter: 12)
    NSColor.white.setStroke()
    ring.lineWidth = 4
    ring.stroke()
    DesignColor.accent.nsColor.setStroke()
    ring.lineWidth = 2
    ring.stroke()
  }

  /// The corner or edge of a box, or the middle of a line, which bends it. `position` is on the
  /// image, and `diameter` is all of it.
  private func drawDisc(at position: CGPoint, diameter: CGFloat) {
    let disc = circle(at: position, diameter: diameter - 2)
    NSGraphicsContext.saveGraphicsState()
    Elevation(y: 0.5, blur: 2, opacity: 0.35).nsShadow.set()
    NSColor.white.setFill()
    circle(at: position, diameter: diameter).fill()
    NSGraphicsContext.restoreGraphicsState()
    DesignColor.accent.nsColor.setStroke()
    disc.lineWidth = 2
    disc.stroke()
  }

  private func circle(at position: CGPoint, diameter: CGFloat) -> NSBezierPath {
    NSBezierPath(
      ovalIn: CGRect(origin: viewPoint(of: position), size: .zero)
        .insetBy(dx: -diameter / 2, dy: -diameter / 2))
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
