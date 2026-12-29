import AppKit
import CroptCore

/// What marks the selected Annotation, in an Editor and on the Board. It is never part of the Export.
struct SelectionMarks {
  let annotation: any Annotation
  let isTyping: Bool
  /// From positions on the image to those in the view.
  let place: CGAffineTransform

  /// Draws them in the current view, whose y grows downwards.
  @MainActor
  func draw() {
    if let frame = annotation.selectionFrame?.applying(place) {
      if isTyping {
        // Around the label, whose corners are round too.
        drawFrame(frame.insetBy(dx: -2.5, dy: -2.5), radius: 7)
      } else {
        drawFrame(frame)
      }
    }
    // While typing, the pointer places the insertion point.
    guard !isTyping else { return }
    for handle in annotation.handles(tolerance: ImageEditing.pointerTolerance / place.a) {
      let position = handle.position.applying(place)
      switch handle.kind {
      case .box: drawDisc(at: position, diameter: 10)
      case .point: drawRing(at: position)
      case .middle: drawDisc(at: position, diameter: 11)
      }
    }
  }

  /// The edge of a box. White beside the line keeps it visible on any image.
  @MainActor
  private func drawFrame(_ rect: CGRect, radius: CGFloat = 0) {
    let border = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    NSColor.white.withAlphaComponent(0.8).setStroke()
    border.lineWidth = 2
    border.stroke()
    DesignColor.accent.nsColor.setStroke()
    border.lineWidth = 1
    border.stroke()
  }

  /// The end of a line, which shows through.
  @MainActor
  private func drawRing(at position: CGPoint) {
    let ring = circle(at: position, diameter: 12)
    NSColor.white.setStroke()
    ring.lineWidth = 4
    ring.stroke()
    DesignColor.accent.nsColor.setStroke()
    ring.lineWidth = 2
    ring.stroke()
  }

  /// The corner or edge of a box, or the middle of a line, which bends it. `diameter` is all of
  /// it.
  @MainActor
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

  @MainActor
  private func circle(at position: CGPoint, diameter: CGFloat) -> NSBezierPath {
    NSBezierPath(
      ovalIn: CGRect(origin: position, size: .zero)
        .insetBy(dx: -diameter / 2, dy: -diameter / 2))
  }
}
