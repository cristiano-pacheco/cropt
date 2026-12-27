import CoreGraphics

/// An ellipse, or a circle.
struct EllipseAnnotation: ClosedShape {
  let id = AnnotationID()
  var box: CGRect
  var style: AnnotationStyle

  static func add(_ box: CGRect, to path: CGMutablePath) { path.addEllipse(in: box) }
}

extension EditorTool {
  /// Draws ellipses.
  static let ellipse = drawing(
    EllipseAnnotation.self, title: "Ellipse", symbol: "circle", key: "e")
}
