import CoreGraphics

/// An arrow that points at its end.
struct ArrowAnnotation: LineShaped {
  let id = AnnotationID()
  var start: CGPoint
  var end: CGPoint
  var style: AnnotationStyle

  /// The outline of the line and the head together, clockwise from the point.
  private var path: CGPath {
    let length = hypot(end.x - start.x, end.y - start.y)
    let path = CGMutablePath()
    guard length > 0 else { return path }
    // The head grows with the thickness, but never gets longer than the arrow.
    let headLength = min(3 * style.thickness + 6, length)
    let headSide = headLength / 2
    let lineSide = min(style.thickness / 2, headSide / 2)
    let direction = CGVector(dx: (end.x - start.x) / length, dy: (end.y - start.y) / length)
    /// The place `back` from the point, along the arrow, and `side` away from its middle.
    func place(back: CGFloat, side: CGFloat) -> CGPoint {
      CGPoint(
        x: end.x - back * direction.dx - side * direction.dy,
        y: end.y - back * direction.dy + side * direction.dx)
    }
    path.addLines(between: [
      end,
      place(back: headLength, side: headSide),
      place(back: headLength, side: lineSide),
      place(back: length, side: lineSide),
      place(back: length, side: -lineSide),
      place(back: headLength, side: -lineSide),
      place(back: headLength, side: -headSide),
    ])
    path.closeSubpath()
    return path
  }

  var bounds: CGRect { path.boundingBox }

  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool {
    let path = path
    return path.contains(point) || path.isNear(point, distance: tolerance)
  }

  func draw(on canvas: AnnotationCanvas) {
    canvas.context.setFillColor(style.color.cgColor)
    canvas.context.addPath(path)
    canvas.context.fillPath()
  }
}

extension EditorTool {
  /// Draws arrows.
  static let arrow = drawing(
    ArrowAnnotation.self, title: "Arrow", symbol: "arrow.up.right", key: "a")
}
