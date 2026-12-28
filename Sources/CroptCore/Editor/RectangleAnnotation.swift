import CoreGraphics

/// The outline of a rectangle. `FilledRectangleAnnotation` is a kind of its own.
struct RectangleAnnotation: ClosedShape {
  let id = AnnotationID()
  var box: CGRect
  var style: AnnotationStyle

  static var controls: StyleControls { .colorAndThickness }

  static func add(_ box: CGRect, to path: CGMutablePath) { path.addRect(box) }
}

extension EditorTool {
  /// Draws rectangles.
  static let rectangle = drawing(
    RectangleAnnotation.self, title: "Rectangle", symbol: "rectangle", key: "r")
}
