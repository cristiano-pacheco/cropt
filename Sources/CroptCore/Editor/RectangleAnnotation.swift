import CoreGraphics

/// A rectangle. Filled, it is the safest way to hide something.
struct RectangleAnnotation: ClosedShape {
  let id = AnnotationID()
  var box: CGRect
  var style: AnnotationStyle

  static func add(_ box: CGRect, to path: CGMutablePath) { path.addRect(box) }
}

extension EditorTool {
  /// Draws rectangles.
  static let rectangle = drawing(
    RectangleAnnotation.self, title: "Rectangle", symbol: "rectangle", key: "r")
}
