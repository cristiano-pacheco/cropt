import CoreGraphics

/// A smooth line drawn by hand.
struct PencilAnnotation: Freehand {
  let id = AnnotationID()
  var points: [CGPoint]
  var style: AnnotationStyle

  static var controls: StyleControls { .colorAndThickness }

  func draw(on canvas: AnnotationCanvas) {
    paint(style.color, in: canvas.context)
  }
}

extension EditorTool {
  /// Draws by hand.
  static let pencil = freehand(
    PencilAnnotation.self, title: "Pencil", symbol: "scribble.variable", key: "p")
}
