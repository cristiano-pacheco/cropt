import CoreGraphics

/// The outline of a rectangle, with round corners. `FilledRectangleAnnotation` is a kind of its own.
struct RectangleAnnotation: ClosedShape {
  let id = AnnotationID()
  var box: CGRect
  var style: AnnotationStyle

  static var controls: StyleControls { .colorAndThickness }

  static func add(_ box: CGRect, to path: CGMutablePath) { path.addRect(box) }

  static func addLine(_ box: CGRect, width: CGFloat, to path: CGMutablePath) {
    let radius = min(2 * width, min(box.width, box.height) / 4)
    path.addRoundedRect(in: box, cornerWidth: radius, cornerHeight: radius)
  }
}

extension EditorTool {
  /// Draws rectangles.
  static let rectangle = drawing(
    RectangleAnnotation.self, title: "Rectangle", symbol: "rectangle", key: "r")
}
