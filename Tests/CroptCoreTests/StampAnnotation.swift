import CoreGraphics
import CroptCore

/// An Annotation without anything to change, for tests about drawing.
protocol FixedAnnotation: Annotation {}

extension FixedAnnotation {
  var anchors: [CGPoint] {
    get { [] }
    set {}
  }
  static var controls: StyleControls { .none }
  var style: AnnotationStyle {
    get { AnnotationStyle() }
    set {}
  }
  var handles: [AnnotationHandle] { [] }
  func move(by distance: CGVector) {}
  func resize(with handle: AnnotationHandle.Kind, to point: CGPoint) {}
}

/// The simplest Annotation: one flat colour. It stands in for the real kinds, which have their own
/// tests, so the Editor's own rules can be tested without them.
struct StampAnnotation: FixedAnnotation {
  var id = AnnotationID()
  var bounds: CGRect
  var color = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)

  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool {
    bounds.insetBy(dx: -tolerance, dy: -tolerance).contains(point)
  }

  func draw(on canvas: AnnotationCanvas) {
    canvas.context.setFillColor(color)
    canvas.context.fill(bounds)
  }
}

/// Shows what is beneath it upside down, as a Redaction would show it blurred.
struct MirrorAnnotation: FixedAnnotation {
  var id = AnnotationID()
  var bounds: CGRect

  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool { bounds.contains(point) }

  func draw(on canvas: AnnotationCanvas) {
    guard let beneath = canvas.pixelsBeneath(in: bounds) else { return }
    canvas.context.translateBy(x: 0, y: bounds.minY + bounds.maxY)
    canvas.context.scaleBy(x: 1, y: -1)
    canvas.draw(beneath, in: bounds)
  }
}

/// Darkens the image except where any of its kind is, as Spotlights do.
struct WindowAnnotation: FixedAnnotation {
  var id = AnnotationID()
  var opening: CGRect
  var bounds: CGRect { .infinite }

  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool { opening.contains(point) }

  func draw(on canvas: AnnotationCanvas) {
    let all = canvas.annotations.compactMap { $0 as? WindowAnnotation }
    guard all.first?.id == id else { return }  // The first one draws for all of them.
    canvas.context.addRect(canvas.imageBounds)
    canvas.context.addRects(all.map(\.opening))
    canvas.context.setFillColor(CGColor(gray: 0, alpha: 1))
    canvas.context.fillPath(using: .evenOdd)
  }
}
