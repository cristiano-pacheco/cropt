import CoreGraphics

/// An Annotation that goes straight from one point to another. It gets moving, resizing and a
/// handle at each end from here.
protocol LineShaped: DrawnByDragging {
  var start: CGPoint { get set }
  var end: CGPoint { get set }
  init(id: AnnotationID, start: CGPoint, end: CGPoint, style: AnnotationStyle)
}

extension LineShaped {
  var anchors: [CGPoint] {
    get { [start, end] }
    set { (start, end) = (newValue[0], newValue[1]) }
  }

  static var controls: StyleControls { .colorAndThickness }
  static var drawingHandle: AnnotationHandle.Kind { .end }

  init(at point: CGPoint, style: AnnotationStyle) {
    self.init(
      id: AnnotationID(), start: point.onWholePixels, end: point.onWholePixels, style: style)
  }

  /// Goes up, from left to right.
  static func example(in box: CGRect, style: AnnotationStyle) -> (any Annotation)? {
    Self(
      id: AnnotationID(), start: CGPoint(x: box.minX, y: box.maxY),
      end: CGPoint(x: box.maxX, y: box.minY),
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

  mutating func resizeEvenly(
    with handle: AnnotationHandle.Kind, to point: CGPoint, within area: CGRect?
  ) {
    guard handle != .middle else { return resize(with: handle, to: point) }
    let fixed = handle == .start ? end : start
    let (across, down) = (point.x - fixed.x, point.y - fixed.y)
    let turn = CGFloat.pi / 4
    let angle = (atan2(down, across) / turn).rounded() * turn
    // -1, 0 or 1 each, also for a diagonal, so the end is always on whole pixels.
    let (x, y) = (cos(angle).rounded(), sin(angle).rounded())
    var steps = (x * across + y * down) / (x * x + y * y)
    if let area {
      if x != 0 { steps = min(steps, x > 0 ? area.maxX - fixed.x : fixed.x - area.minX) }
      if y != 0 { steps = min(steps, y > 0 ? area.maxY - fixed.y : fixed.y - area.minY) }
    }
    steps = steps.rounded()
    resize(with: handle, to: CGPoint(x: fixed.x + x * steps, y: fixed.y + y * steps))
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
