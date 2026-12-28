import CoreGraphics

/// The thin edge and the soft shadow that keep a mark visible on any image.
///
/// On a light page the white edge cannot be seen, so the mark looks flat.
struct MarkOutline {
  /// How wide the edge is on each side of the mark, in pixels of the original image.
  let width: CGFloat
  /// How far the shadow lies below the mark.
  private let drop: CGFloat
  private let blur: CGFloat
  private let color: CGColor

  /// `unit` is how large the parts of the mark are, such as the shaft of an arrow. Returns `nil`
  /// when `style` has no outline.
  init?(of style: AnnotationStyle, unit: CGFloat) {
    guard let least = style.leastOutline else { return nil }
    width = max(0.09 * unit, least)
    drop = 0.15 * unit
    blur = 0.6 * unit
    color =
      style.color.brightness > 0.75
      ? CGColor(srgbRed: 43 / 255, green: 43 / 255, blue: 48 / 255, alpha: 1)
      : CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
  }

  /// What a mark that covers `area` covers with its outline and shadow.
  func bounds(around area: CGRect) -> CGRect {
    // The blur fades out a little further than its own size.
    let edge = area.insetBy(dx: -width, dy: -width)
    return edge.union(edge.offsetBy(dx: 0, dy: drop).insetBy(dx: -1.5 * blur, dy: -1.5 * blur))
      .insetBy(dx: -1, dy: -1)
  }

  /// Makes `context` draw in the colour of the edge, and cast the shadow.
  func prepare(_ canvas: AnnotationCanvas) {
    let scale = canvas.shadowScale
    canvas.context.setShadow(
      offset: CGSize(width: 0, height: drop * scale.dy), blur: blur * scale.blur,
      color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.28))
    canvas.context.setStrokeColor(color)
    canvas.context.setFillColor(color)
  }
}

extension AnnotationCanvas {
  /// Shadows ignore the scale and the direction of the context. This is what to multiply their
  /// distance and blur with.
  fileprivate var shadowScale: (dy: CGFloat, blur: CGFloat) {
    let down = context.convertToDeviceSpace(CGSize(width: 0, height: 1)).height
    return (down, abs(down))
  }

  /// Fills `path` with the colour of `style`. `unit` is how large its parts are.
  func fill(_ path: CGPath, unit: CGFloat, style: AnnotationStyle) {
    if let outline = MarkOutline(of: style, unit: unit) {
      context.saveGState()
      outline.prepare(self)
      context.setLineWidth(2 * outline.width)
      context.setLineJoin(.round)
      context.addPath(path)
      context.strokePath()
      context.restoreGState()
    }
    context.setFillColor(style.color.cgColor)
    context.addPath(path)
    context.fillPath()
  }
}

extension AnnotationColor {
  /// How bright the eye finds it, from 0 to 1.
  var brightness: Double { 0.299 * red + 0.587 * green + 0.114 * blue }
}
