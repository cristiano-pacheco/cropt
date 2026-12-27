import CoreGraphics

/// An Annotation that goes straight from one point to another. It gets moving, resizing and a handle
/// at each end from here.
protocol LineShaped: DrawnByDragging {
  var start: CGPoint { get set }
  var end: CGPoint { get set }
  init(start: CGPoint, end: CGPoint, style: AnnotationStyle)
}

extension LineShaped {
  static var controls: StyleControls { .line }
  static var drawingHandle: AnnotationHandle.Kind { .point(1) }

  init(at point: CGPoint, style: AnnotationStyle) {
    self.init(start: point.onWholePixels, end: point.onWholePixels, style: style)
  }

  var selectionFrame: CGRect? { nil }

  var handles: [AnnotationHandle] {
    [AnnotationHandle(.point(0), at: start), AnnotationHandle(.point(1), at: end)]
  }

  mutating func move(by distance: CGVector) {
    start = CGPoint(x: start.x + distance.dx, y: start.y + distance.dy)
    end = CGPoint(x: end.x + distance.dx, y: end.y + distance.dy)
  }

  mutating func resize(with handle: AnnotationHandle.Kind, to point: CGPoint) {
    guard case .point(let index) = handle else { return }
    var point = point.onWholePixels
    // With both ends in one place there would be nothing to see or to take hold of.
    if point == (index == 0 ? end : start) { point.x += 1 }
    if index == 0 { start = point } else { end = point }
  }
}

extension CGPoint {
  fileprivate var onWholePixels: CGPoint { CGPoint(x: x.rounded(), y: y.rounded()) }
}

extension CGPath {
  /// Whether `point` is at most `distance` away from the line of this path.
  func isNear(_ point: CGPoint, distance: CGFloat) -> Bool {
    guard distance > 0 else { return false }
    return copy(strokingWithWidth: 2 * distance, lineCap: .round, lineJoin: .round, miterLimit: 1)
      .contains(point)
  }
}
