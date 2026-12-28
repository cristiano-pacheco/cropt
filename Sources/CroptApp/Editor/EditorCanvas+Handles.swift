import AppKit
import CroptCore

/// What marks the selected Annotation. It is never part of the Export.
extension EditorCanvas {
  private static let handleSize: CGFloat = 9
  /// The colour `accent` of docs/design/design.md.
  private static let handleColor = NSColor(
    srgbRed: 11 / 255, green: 99 / 255, blue: 229 / 255, alpha: 1)

  func drawOverlay() {
    if editor.tool == .crop {
      drawCrop()
    } else if let annotation = editor.selectedAnnotation {
      if let frame = annotation.selectionFrame {
        drawFrame(viewRect(of: frame).insetBy(dx: -3, dy: -3))  // Beside it, not over it.
      }
      // While typing, the pointer places the insertion point.
      guard !editor.isTyping else { return }
      for handle in annotation.handles(tolerance: toleranceInPixels) {
        switch handle.kind {
        case .box: drawHandle(at: handle.position)
        case .point: drawRing(at: handle.position)
        case .middle: drawDisc(at: handle.position)
        }
      }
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

  /// The end of a line, which shows through. `position` is on the image.
  private func drawRing(at position: CGPoint) {
    let ring = circle(at: position, diameter: 12)
    NSColor.white.setStroke()
    ring.lineWidth = 4
    ring.stroke()
    Self.handleColor.setStroke()
    ring.lineWidth = 2
    ring.stroke()
  }

  /// The middle of a line, which bends it. `position` is on the image.
  private func drawDisc(at position: CGPoint) {
    let disc = circle(at: position, diameter: 9)
    NSColor.white.setFill()
    disc.fill()
    Self.handleColor.setStroke()
    disc.lineWidth = 2
    disc.stroke()
  }

  private func circle(at position: CGPoint, diameter: CGFloat) -> NSBezierPath {
    NSBezierPath(
      ovalIn: CGRect(origin: viewPoint(of: position), size: .zero)
        .insetBy(dx: -diameter / 2, dy: -diameter / 2))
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
