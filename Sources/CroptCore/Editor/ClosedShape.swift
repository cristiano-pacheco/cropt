import CoreGraphics

/// A box with an outline, which can be filled when its `controls` offer that.
protocol ClosedShape: BoxShaped {
  /// Adds the outline of the shape that fills `box` to `path`.
  static func add(_ box: CGRect, to path: CGMutablePath)
}

extension AnnotationChoice {
  /// Whether a shape is outlined or filled.
  public static let fill = AnnotationChoice(title: "Fill", standard: .outlined, others: [.filled])
}

extension AnnotationChoice.Option {
  /// Only the outline is drawn.
  public static let outlined = Self(title: "Outlined", symbol: "square")
  /// All of the shape is drawn. It hides what is beneath it.
  public static let filled = Self(title: "Filled", symbol: "square.fill", usesSizes: false)
}

extension ClosedShape {
  private static func path(in box: CGRect) -> CGPath {
    let path = CGMutablePath()
    add(box, to: path)
    return path
  }

  static var controls: StyleControls { .colorAndThickness.with(.fill) }

  private var isFilled: Bool {
    Self.controls.choices.contains(.fill) && style[.fill] == .filled
  }

  /// The outline lies inside the box, so both styles cover the same place. In a small box it is
  /// thinner, or it would not fit.
  private var lineWidth: CGFloat { min(style.thickness, min(box.width, box.height) / 2) }
  private var outline: CGPath {
    Self.path(in: box.insetBy(dx: lineWidth / 2, dy: lineWidth / 2))
  }

  static func example(in box: CGRect, style: AnnotationStyle) -> (any Annotation)? {
    Self(box: box, style: style)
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
