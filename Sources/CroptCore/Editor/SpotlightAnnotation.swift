import CoreGraphics

/// A box that stays clear while the rest of the image is darkened.
///
/// All Spotlights share one darkening, so every box stays clear, also where they overlap. It lies
/// where the lowest Spotlight is: Annotations below it are darkened with the image, and Annotations
/// above it stand out. More Spotlights therefore change nothing about what already stands out.
/// Deleting the lowest one moves the darkening up to the next. A crop changes nothing: when it
/// leaves out every box, all that remains is dark, until the user undoes or resets the crop.
///
/// A clear box only leaves the darkening out. It never draws the image again, so what a Redaction
/// or a filled rectangle hides stays hidden in it, above and below.
struct SpotlightAnnotation: BoxShaped {
  var id = AnnotationID()
  var box: CGRect
  /// There is nothing to choose, because the darkening belongs to all Spotlights.
  var style: AnnotationStyle
  var staysInImage: Bool { true }

  static var controls: StyleControls { .none }

  /// How much of the light the darkening takes away.
  private static let darkness = 0.6

  var bounds: CGRect { .infinite }
  var drawnArea: CGRect { box }
  var isSeeThrough: Bool { true }

  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool {
    box.insetBy(dx: -tolerance, dy: -tolerance).contains(point)
  }

  func draw(on canvas: AnnotationCanvas) {
    let all = canvas.annotations.compactMap { $0 as? Self }
    guard all.first?.id == id else { return }  // The lowest one draws for all of them.
    let image = CGMutablePath()
    image.addRect(canvas.imageBounds)
    let clear = CGMutablePath()
    clear.addRects(all.map(\.box))
    canvas.context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: Self.darkness))
    canvas.context.addPath(image.subtracting(clear))
    canvas.context.fillPath()
  }
}

extension EditorTool {
  /// Places Spotlights.
  static let spotlight = drawing(
    SpotlightAnnotation.self, title: "Spotlight", symbol: "flashlight.on.fill", key: "s")
}
