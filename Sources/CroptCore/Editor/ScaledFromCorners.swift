import CoreGraphics

/// An Annotation that keeps its proportions, such as text. Its corners make it larger or smaller,
/// and `style.thickness` is its size. It gets moving, resizing and four handles from here.
protocol ScaledFromCorners: Annotation {
  /// What it covers now, which follows from its place, its size and what it says.
  var box: CGRect { get }
  /// The top left corner of `box`.
  var origin: CGPoint { get set }
  /// The sizes the handles can give it.
  static var sizeLimits: ClosedRange<CGFloat> { get }
  /// Changes what else depends on the size, after a handle changed `style.thickness`.
  mutating func sizeChanged(from old: CGFloat)
}

extension ScaledFromCorners {
  mutating func sizeChanged(from old: CGFloat) {}

  var handles: [AnnotationHandle] {
    [BoxHandle.topLeft, .topRight, .bottomRight, .bottomLeft].map {
      AnnotationHandle(.box($0), at: $0.position(on: box))
    }
  }

  mutating func move(by distance: CGVector) {
    origin = CGPoint(x: origin.x + distance.dx, y: origin.y + distance.dy)
  }

  mutating func resize(with handle: AnnotationHandle.Kind, to point: CGPoint) {
    guard case .box(let corner) = handle, corner.horizontal != 0, corner.vertical != 0,
      box.width > 0, box.height > 0
    else { return }
    // The corner across stays where it is.
    let fixed = CGPoint(
      x: corner.horizontal > 0 ? box.minX : box.maxX, y: corner.vertical > 0 ? box.minY : box.maxY)
    let scale = max(
      (point.x - fixed.x) * corner.horizontal / box.width,
      (point.y - fixed.y) * corner.vertical / box.height)
    let old = style.thickness
    let size = (old * scale).rounded()
    style.thickness = min(max(size, Self.sizeLimits.lowerBound), Self.sizeLimits.upperBound)
    sizeChanged(from: old)
    origin = CGPoint(
      x: corner.horizontal > 0 ? fixed.x : fixed.x - box.width,
      y: corner.vertical > 0 ? fixed.y : fixed.y - box.height)
  }
}
