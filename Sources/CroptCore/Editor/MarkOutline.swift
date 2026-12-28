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

  /// `unit` is how large the parts of the mark are, such as the shaft of an arrow, and `edge` how
  /// many of them the edge is wide. An edge of 0 leaves only the shadow. Returns `nil` when `style`
  /// has no outline.
  init?(of style: AnnotationStyle, unit: CGFloat, edge: CGFloat = 0.09) {
    guard let least = style.leastOutline else { return nil }
    width = edge > 0 ? max(edge * unit, least) : 0
    drop = 0.15 * unit
    blur = 0.6 * unit
    color =
      style.color.brightness > 0.75
      ? CGColor(srgbRed: 43 / 255, green: 43 / 255, blue: 48 / 255, alpha: 1)
      : CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
  }

  /// The outline of a line that is `width` thick.
  init?(ofLine style: AnnotationStyle, width: CGFloat) {
    self.init(of: style, unit: 1.5 * width)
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
      offset: CGSize(width: 0, height: -drop * scale), blur: blur * scale,
      color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.28))
    canvas.context.setStrokeColor(color)
    canvas.context.setFillColor(color)
  }
}

extension AnnotationCanvas {
  /// What to multiply the size of a shadow with. Shadows ignore the scale of the context, and `ctm`
  /// has the part of it they ignore: a window at 2x still measures them in points. For them, y
  /// always grows upwards.
  fileprivate var shadowScale: CGFloat {
    hypot(context.ctm.c, context.ctm.d)
  }

  /// Draws a line along `path` in the colour of `style`, with round ends.
  func stroke(_ path: CGPath, width: CGFloat, style: AnnotationStyle) {
    context.setLineCap(.round)
    context.setLineJoin(.round)
    if let outline = MarkOutline(ofLine: style, width: width) {
      context.saveGState()
      outline.prepare(self)
      context.setLineWidth(width + 2 * outline.width)
      context.addPath(path)
      context.strokePath()
      context.restoreGState()
    }
    context.setStrokeColor(style.color.cgColor)
    context.setLineWidth(width)
    context.addPath(path)
    context.strokePath()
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

  /// Black or white, whichever is easier to read on this colour. White letters win on red and blue:
  /// the eye sees more contrast there than the formula of WCAG 2 says.
  var contrasting: AnnotationColor {
    brightness > 0.6 ? .black : Self(red: 1, green: 1, blue: 1)
  }
}
