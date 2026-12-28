import AppKit

extension NSView {
  /// Draws the white card behind the content of a floating window. Call it from `draw(_:)`.
  ///
  /// `edge` is how light the line around it is, from 0 to 1. The line keeps the card visible over a
  /// white window.
  func drawCard(cornerRadius: CGFloat, edge: CGFloat = 0.75) {
    let card = NSBezierPath(
      roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: cornerRadius, yRadius: cornerRadius)
    DesignColor.surface.nsColor.setFill()
    card.fill()
    NSColor(white: edge, alpha: 1).setStroke()
    card.stroke()
  }
}
