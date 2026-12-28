import CoreGraphics

/// A smooth line drawn by hand.
struct PencilAnnotation: Freehand {
  var id = AnnotationID()
  var points: [CGPoint]
  var style: AnnotationStyle

  static var controls: StyleControls { .colorAndThickness }

  var bounds: CGRect {
    let area = strokeBounds
    return MarkOutline(ofLine: style, width: style.thickness)?.bounds(around: area) ?? area
  }

  func draw(on canvas: AnnotationCanvas) {
    paintOutline(on: canvas)
    paint(style.color, in: canvas.context)
  }
}

extension EditorTool {
  /// Draws by hand.
  static let pencil = freehand(
    PencilAnnotation.self, title: "Pencil", symbol: "scribble.variable", key: "p")
}
