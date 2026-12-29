import CoreGraphics
import CoreText

/// A number in a circle.
///
/// It does not store its number, which is its place among the Counters: the first one placed is 1.
/// So the sequence never has a gap. When one is deleted, the later ones move up, and undo, which
/// brings the whole list back, also brings every number back.
struct CounterAnnotation: ScaledFromCorners {
  var id = AnnotationID()
  var center: CGPoint
  /// `thickness` is the width of the circle.
  var style: AnnotationStyle

  static let sizeLimits: ClosedRange<CGFloat> = 12...512

  var anchors: [CGPoint] {
    get { [center] }
    set { center = newValue[0] }
  }

  static var usualSize: CGFloat { 4.4 }
  static var sharesColor: Bool { false }
  static var controls: StyleControls {
    StyleControls(hasColor: true, sizes: StyleControls.Sizes(title: "Size"))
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

  private var outlineUnit: CGFloat { style.thickness / 3 }

  var bounds: CGRect {
    MarkOutline(of: style, unit: outlineUnit)?.bounds(around: box) ?? box
  }

  var selectionFrame: CGRect? { box }

  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool {
    hypot(point.x - center.x, point.y - center.y) <= style.thickness / 2 + tolerance
  }

  func draw(on canvas: AnnotationCanvas) {
    let circle = CGMutablePath()
    circle.addEllipse(in: box)
    canvas.fill(circle, unit: outlineUnit, style: style)

    let counters = canvas.annotations.filter { $0 is CounterAnnotation }
    let place = counters.firstIndex { $0.id == id }.map { $0 + 1 }
    guard let value = canvas.counterNumbers[id] ?? place else { return }
    let number = line(String(value))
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
    title: "Counter", symbol: "1.circle", key: "n", movesSelected: true,
    kind: CounterAnnotation.self
  ) { SelectionDrag(selectedAt: $0) ?? CounterDrag($0) }
}
