import CoreGraphics

/// The outline of a rectangle, with round corners. `FilledRectangleAnnotation` is a kind of its own.
struct RectangleAnnotation: ClosedShape {
  var id = AnnotationID()
  var box: CGRect
  var style: AnnotationStyle

  static var controls: StyleControls { .colorAndThickness }

  // The handles are enough: a frame would cover its line.
  var selectionFrame: CGRect? { nil }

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
