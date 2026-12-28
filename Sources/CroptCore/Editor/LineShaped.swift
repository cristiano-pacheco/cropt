import CoreGraphics

/// An Annotation that goes straight from one point to another. It gets moving, resizing and a
/// handle at each end from here.
protocol LineShaped: DrawnByDragging {
  var start: CGPoint { get set }
  var end: CGPoint { get set }
  init(start: CGPoint, end: CGPoint, style: AnnotationStyle)
}

extension LineShaped {
  static var controls: StyleControls { .colorAndThickness }
  static var drawingHandle: AnnotationHandle.Kind { .end }

  init(at point: CGPoint, style: AnnotationStyle) {
    self.init(start: point.onWholePixels, end: point.onWholePixels, style: style)
  }

  /// Goes up, from left to right.
  static func example(in box: CGRect, style: AnnotationStyle) -> (any Annotation)? {
    Self(
      start: CGPoint(x: box.minX, y: box.maxY), end: CGPoint(x: box.maxX, y: box.minY),
      style: style)
  }

  var selectionFrame: CGRect? { nil }

  var handles: [AnnotationHandle] { endHandles }

  var endHandles: [AnnotationHandle] {
    [AnnotationHandle(.start, at: start), AnnotationHandle(.end, at: end)]
  }

  mutating func move(by distance: CGVector) {
    start = CGPoint(x: start.x + distance.dx, y: start.y + distance.dy)
    end = CGPoint(x: end.x + distance.dx, y: end.y + distance.dy)
  }

  mutating func resize(with handle: AnnotationHandle.Kind, to point: CGPoint) {
    moveEnd(handle, to: point)
  }

  mutating func moveEnd(_ handle: AnnotationHandle.Kind, to point: CGPoint) {
    var point = point.onWholePixels
    // With both ends in one place there would be nothing to see or to take hold of.
    if point == (handle == .start ? end : start) { point.x += 1 }
    switch handle {
    case .start: start = point
    case .end: end = point
    default: break
    }
  }
}

extension AnnotationHandle.Kind {
  /// Where a line starts.
  fileprivate static let start = Self.point(0)
  /// Where a line ends, which is where an arrow points.
  fileprivate static let end = Self.point(1)
}

extension CGPoint {
  /// The nearest corner of a pixel.
  var onWholePixels: CGPoint { CGPoint(x: x.rounded(), y: y.rounded()) }
}

extension CGPath {
  /// Whether `point` is at most `distance` away from the line of this path.
  func isNear(_ point: CGPoint, distance: CGFloat) -> Bool {
    guard distance > 0 else { return false }
    return copy(strokingWithWidth: 2 * distance, lineCap: .round, lineJoin: .round, miterLimit: 1)
      .contains(point)
  }
}
