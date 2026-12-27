import CoreGraphics
import CoreText

/// A number in a circle.
///
/// It does not store its number, which is its place among the Counters: the first one placed is 1.
/// So the sequence never has a gap. When one is deleted, the later ones move up, and undo, which
/// brings the whole list back, also brings every number back.
struct CounterAnnotation: ScaledFromCorners {
  let id = AnnotationID()
  var center: CGPoint
  /// `thickness` is the width of the circle.
  var style: AnnotationStyle

  static let sizeLimits: ClosedRange<CGFloat> = 12...512
  static var ownStyle: AnnotationStyle? { AnnotationStyle(color: .red, thickness: 48) }
  static var controls: StyleControls {
    StyleControls(
      hasColor: true,
      sizes: StyleControls.Sizes(title: "Size", values: [24, 32, 48, 64, 96, 128]))
  }

  var box: CGRect {
    CGRect(origin: center, size: .zero)
      .insetBy(dx: -style.thickness / 2, dy: -style.thickness / 2)
  }

  var origin: CGPoint {
    get { box.origin }
    set {
      center = CGPoint(x: newValue.x + style.thickness / 2, y: newValue.y + style.thickness / 2)
    }
  }

  var bounds: CGRect { box }
  // The handles are enough, as for a rectangle.
  var selectionFrame: CGRect? { nil }

  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool {
    hypot(point.x - center.x, point.y - center.y) <= style.thickness / 2 + tolerance
  }

  func draw(on canvas: AnnotationCanvas) {
    canvas.context.setFillColor(style.color.cgColor)
    canvas.context.fillEllipse(in: box)

    let counters = canvas.annotations.filter { $0 is CounterAnnotation }
    guard let index = counters.firstIndex(where: { $0.id == id }) else { return }
    let number = line(String(index + 1))
    let ink = number.inkBounds
    canvas.draw(number, at: CGPoint(x: center.x - ink.midX, y: center.y + ink.midY))
  }

  /// The number, as large as the circle has room for. Three digits are smaller than one.
  private func line(_ number: String) -> CTLine {
    func line(size: CGFloat) -> CTLine {
      Lettering.line(number, font: Lettering.font(size: size), color: style.color.contrasting)
    }
    let size = style.thickness * 0.6
    let usual = line(size: size)
    let room = style.thickness * 0.76
    let width = usual.inkBounds.width
    return width > room ? line(size: size * room / width) : usual
  }
}

extension AnnotationColor {
  /// Black or white, whichever is easier to read on this colour.
  var contrasting: AnnotationColor {
    // How bright the eye finds each part.
    let brightness = 0.299 * red + 0.587 * green + 0.114 * blue
    return brightness > 0.6 ? .black : Self(red: 1, green: 1, blue: 1)
  }
}

/// Places a Counter where the user presses. It follows the pointer until the release.
private struct CounterDrag: EditorDrag {
  let press: EditorPress
  let new: CounterAnnotation

  init(_ press: EditorPress) {
    self.press = press
    new = CounterAnnotation(center: press.point, style: press.style)
  }

  var selection: AnnotationID? { new.id }

  mutating func content(at point: CGPoint) -> EditorContent {
    var content = press.content
    var counter = new
    // The middle stays in what the user sees, or it could not be taken hold of again.
    counter.center = point.limited(to: content.crop).onWholePixels
    content.annotations.append(counter)
    return content
  }
}

extension EditorTool {
  /// Places Counters.
  static let counter = EditorTool(
    title: "Counter", symbol: "1.circle", key: "n", kind: CounterAnnotation.self
  ) { SelectionDrag(handleAt: $0) ?? CounterDrag($0) }
}
