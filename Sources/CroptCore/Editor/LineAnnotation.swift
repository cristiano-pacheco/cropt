import CoreGraphics

/// A straight line with round ends.
struct LineAnnotation: LineShaped {
  let id = AnnotationID()
  var start: CGPoint
  var end: CGPoint
  var style: AnnotationStyle

  private var path: CGPath {
    let path = CGMutablePath()
    path.move(to: start)
    path.addLine(to: end)
    return path
  }

  var bounds: CGRect {
    MarkOutline(ofLine: style, width: style.thickness)?.bounds(around: drawnArea) ?? drawnArea
  }

  var drawnArea: CGRect {
    path.boundingBox.insetBy(dx: -style.thickness / 2, dy: -style.thickness / 2)
  }

  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool {
    path.isNear(point, distance: style.thickness / 2 + tolerance)
  }

  func draw(on canvas: AnnotationCanvas) {
    canvas.stroke(path, width: style.thickness, style: style)
  }
}

extension EditorTool {
  /// Draws lines.
  static let line = drawing(LineAnnotation.self, title: "Line", symbol: "line.diagonal", key: "l")
}
