import CoreGraphics

/// An Annotation that fills a box. It gets moving, resizing and the eight handles from here.
///
/// The box always covers whole pixels, so its edges are sharp and hide what they cover.
protocol BoxShaped: DrawnByDragging {
  var box: CGRect { get set }
  init(box: CGRect, style: AnnotationStyle)
}

extension BoxShaped {
  static var drawingHandle: AnnotationHandle.Kind { .box(.bottomRight) }

  init(at point: CGPoint, style: AnnotationStyle) {
    let origin = CGPoint(x: point.x.rounded(), y: point.y.rounded())
    self.init(box: CGRect(origin: origin, size: .zero), style: style)
  }

  var bounds: CGRect { box }
  // The handles show where the box is, and a frame would cover a thin outline.
  var selectionFrame: CGRect? { nil }

  var handles: [AnnotationHandle] {
    BoxHandle.allCases.map { AnnotationHandle(.box($0), at: $0.position(on: box)) }
  }

  mutating func move(by distance: CGVector) {
    box = box.offsetBy(dx: distance.dx, dy: distance.dy)
  }

  mutating func resize(with handle: AnnotationHandle.Kind, to point: CGPoint) {
    guard case .box(let handle) = handle else { return }
    box = handle.resizing(box, to: point)
  }
}
