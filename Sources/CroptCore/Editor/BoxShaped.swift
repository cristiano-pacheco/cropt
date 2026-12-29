import CoreGraphics

/// An Annotation that fills a box. It gets moving, resizing and the eight handles from here.
///
/// The box always covers whole pixels, so its edges are sharp and hide what they cover.
protocol BoxShaped: DrawnByDragging {
  var box: CGRect { get set }
  init(id: AnnotationID, box: CGRect, style: AnnotationStyle)
}

extension BoxShaped {
  var anchors: [CGPoint] {
    get { [box.origin, CGPoint(x: box.maxX, y: box.maxY)] }
    set {
      box = CGRect(
        x: newValue[0].x, y: newValue[0].y, width: newValue[1].x - newValue[0].x,
        height: newValue[1].y - newValue[0].y)
    }
  }

  static var drawingHandle: AnnotationHandle.Kind { .box(.bottomRight) }

  init(at point: CGPoint, style: AnnotationStyle) {
    self.init(
      id: AnnotationID(), box: CGRect(origin: point.onWholePixels, size: .zero), style: style)
  }

  var bounds: CGRect { box }
  var selectionFrame: CGRect? { box }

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

  mutating func resizeEvenly(
    with handle: AnnotationHandle.Kind, to point: CGPoint, within area: CGRect?
  ) {
    guard case .box(let handle) = handle else { return }
    let isNew = box.width == 0 || box.height == 0
    box = handle.resizing(
      box, to: point, ratio: isNew ? 1 : box.width / box.height, within: area)
  }
}
