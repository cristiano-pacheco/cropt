import CoreGraphics

/// An arrow that points at its end. It can be bent.
struct ArrowAnnotation: LineShaped {
  var id: AnnotationID
  var start: CGPoint
  var end: CGPoint
  var style: AnnotationStyle
  /// Where the middle of a bent arrow is: how far from start to end, and how far beside that line,
  /// both as parts of its length. So the bend turns and grows with the arrow. `nil` is straight.
  private var bend: CGPoint?

  init(
    id: AnnotationID = AnnotationID(), start: CGPoint, end: CGPoint, style: AnnotationStyle
  ) {
    self.id = id
    self.start = start
    self.end = end
    self.style = style
  }

  static var usualSize: CGFloat { 1.4 }
  static var controls: StyleControls { .colorAndThickness.with(.arrow) }

  /// The point halfway along the arrow. Setting it bends the arrow.
  var middle: CGPoint {
    get {
      let bend = bend ?? CGPoint(x: 0.5, y: 0)
      let (across, down) = (end.x - start.x, end.y - start.y)
      return CGPoint(
        x: start.x + bend.x * across - bend.y * down, y: start.y + bend.x * down + bend.y * across)
    }
    set {
      let (across, down) = (end.x - start.x, end.y - start.y)
      let square = across * across + down * down
      guard square > 0 else { return }
      let (x, y) = (newValue.x - start.x, newValue.y - start.y)
      bend = CGPoint(x: (x * across + y * down) / square, y: (y * across - x * down) / square)
    }
  }

  var handles: [AnnotationHandle] { endHandles + [AnnotationHandle(.middle, at: middle)] }

  mutating func resize(with handle: AnnotationHandle.Kind, to point: CGPoint) {
    if handle == .middle { middle = point } else { moveEnd(handle, to: point) }
  }

  mutating func settle(within distance: CGFloat) {
    let straight = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
    if hypot(middle.x - straight.x, middle.y - straight.y) <= distance { bend = nil }
  }

  private var shape: ArrowShape {
    let form: ArrowShape.Form =
      switch style[.arrow] {
      case .straight: .straight
      case .double: .double
      default: .tapered
      }
    return ArrowShape(
      from: start, through: middle, to: end, thickness: style.thickness, form: form)
  }

  var drawnArea: CGRect { shape.path.boundingBoxOfPath }

  var bounds: CGRect {
    let shape = shape
    let area = shape.path.boundingBoxOfPath
    return MarkOutline(of: style, unit: shape.unit)?.bounds(around: area) ?? area
  }

  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool {
    let path = shape.path
    return path.contains(point) || path.isNear(point, distance: tolerance)
  }

  func draw(on canvas: AnnotationCanvas) {
    let shape = shape
    canvas.fill(shape.path, unit: shape.unit, style: style)
  }
}

extension AnnotationChoice {
  /// What an arrow looks like.
  public static let arrow = AnnotationChoice(
    title: "Arrow style", standard: .tapered, others: [.straight, .double])
}

extension AnnotationChoice.Option {
  /// The shaft gets thinner towards the start.
  public static let tapered = Self(title: "Tapered", symbol: "arrow.up.right")
  /// The shaft is equally thick everywhere.
  public static let straight = Self(title: "Straight", symbol: "arrow.right")
  /// With a head at both ends.
  public static let double = Self(title: "Double", symbol: "arrow.left.and.right")
}

extension EditorTool {
  /// Draws arrows.
  static let arrow = drawing(
    ArrowAnnotation.self, title: "Arrow", symbol: "arrow.up.right", key: "a")
}
