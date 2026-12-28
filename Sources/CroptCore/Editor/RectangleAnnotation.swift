import CoreGraphics

/// A rectangle, with round corners when it is only a line. Filled, it has square ones, and is the safest way to hide something.
struct RectangleAnnotation: ClosedShape {
  let id = AnnotationID()
  var box: CGRect
  var style: AnnotationStyle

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
