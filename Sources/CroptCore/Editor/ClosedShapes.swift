import CoreGraphics

/// A box with an outline, which can be filled.
protocol ClosedShape: BoxShaped {
  /// The outline of the shape that fills `box`.
  static func path(in box: CGRect) -> CGPath
}

extension AnnotationChoice {
  /// Whether a shape is outlined or filled.
  public static let fill = AnnotationChoice(title: "Fill", standard: .outlined, others: [.filled])
}

extension AnnotationChoice.Option {
  /// Only the outline is drawn.
  public static let outlined = Self(title: "Outlined", symbol: "square")
  /// All of the shape is drawn. It hides what is beneath it.
  public static let filled = Self(title: "Filled", symbol: "square.fill")
}

extension ClosedShape {
  static var controls: StyleControls { .line.with(.fill) }

  private var isFilled: Bool { style[.fill] == .filled }

  /// The outline lies inside the box, so both styles cover the same place. In a small box it is
  /// thinner, or it would not fit.
  private var lineWidth: CGFloat { min(style.thickness, min(box.width, box.height) / 2) }
  private var outline: CGPath {
    Self.path(in: box.insetBy(dx: lineWidth / 2, dy: lineWidth / 2))
  }

  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool {
    // Inside an outline, the user points at something else.
    if isFilled, Self.path(in: box).contains(point) { return true }
    return outline.isNear(point, distance: lineWidth / 2 + tolerance)
  }

  func draw(on canvas: AnnotationCanvas) {
    if isFilled {
      canvas.context.setFillColor(style.color.cgColor)
      canvas.context.addPath(Self.path(in: box))
      canvas.context.fillPath()
    } else {
      canvas.context.setStrokeColor(style.color.cgColor)
      canvas.context.setLineWidth(lineWidth)
      canvas.context.addPath(outline)
      canvas.context.strokePath()
    }
  }
}

/// A rectangle. Filled, it is the safest way to hide something.
struct RectangleAnnotation: ClosedShape {
  let id = AnnotationID()
  var box: CGRect
  var style: AnnotationStyle

  static func path(in box: CGRect) -> CGPath { unsafe CGPath(rect: box, transform: nil) }
}

/// An ellipse, or a circle.
struct EllipseAnnotation: ClosedShape {
  let id = AnnotationID()
  var box: CGRect
  var style: AnnotationStyle

  static func path(in box: CGRect) -> CGPath { unsafe CGPath(ellipseIn: box, transform: nil) }
}

extension EditorTool {
  /// Draws rectangles.
  static let rectangle = drawing(
    RectangleAnnotation.self, title: "Rectangle", symbol: "rectangle", key: "r")

  /// Draws ellipses.
  static let ellipse = drawing(
    EllipseAnnotation.self, title: "Ellipse", symbol: "circle", key: "e")
}
