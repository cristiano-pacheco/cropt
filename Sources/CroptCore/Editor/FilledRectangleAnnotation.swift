import CoreGraphics

/// A rectangle that is one colour all over. It is the safest way to hide something: opaque, with
/// square corners, and always over whole pixels.
struct FilledRectangleAnnotation: BoxShaped {
  var id = AnnotationID()
  var box: CGRect
  var style: AnnotationStyle

  static var controls: StyleControls { StyleControls(hasColor: true) }

  var hidesBeneath: Bool { true }

  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool {
    box.insetBy(dx: -tolerance, dy: -tolerance).contains(point)
  }

  func draw(on canvas: AnnotationCanvas) {
    canvas.context.setFillColor(style.color.cgColor)
    canvas.context.fill(box)
  }
}

extension EditorTool {
  /// Draws filled rectangles.
  static let filledRectangle = drawing(
    FilledRectangleAnnotation.self, title: "Filled Rectangle", symbol: "rectangle.fill", key: "f")
}
