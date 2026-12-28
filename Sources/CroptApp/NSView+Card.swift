import AppKit

extension NSView {
  /// Draws the white card behind the content of a floating window. Call it from `draw(_:)`.
  /// The line around it keeps the card visible over a white window.
  func drawCard(cornerRadius: CGFloat) {
    DesignColor.surface.nsColor.setFill()
    NSBezierPath(roundedRect: bounds, xRadius: cornerRadius, yRadius: cornerRadius).fill()
    let isStrong = DisplayOptions.current.increasesContrast
    let width: CGFloat = isStrong ? 1 : 0.5
    let radius = cornerRadius - width / 2
    let edge = NSBezierPath(
      roundedRect: bounds.insetBy(dx: width / 2, dy: width / 2), xRadius: radius, yRadius: radius)
    edge.lineWidth = width
    (isStrong ? DesignColor.strongEdge : .swatchEdge).nsColor.setStroke()
    edge.stroke()
  }
}
