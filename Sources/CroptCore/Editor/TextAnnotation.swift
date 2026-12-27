import CoreGraphics
import CoreText

/// What the user wrote on the image. It has as many lines as the user made: it never breaks one.
struct TextAnnotation: ScaledFromCorners {
  let id = AnnotationID()
  var text: String
  var origin: CGPoint
  /// `thickness` is the size of the font.
  var style: AnnotationStyle

  static let sizeLimits: ClosedRange<CGFloat> = 8...512
  static var ownStyle: AnnotationStyle? { AnnotationStyle(color: .red, thickness: 32) }
  static var controls: StyleControls {
    StyleControls(
      hasColor: true, sizes: StyleControls.Sizes(title: "Size", values: [16, 24, 32, 48, 64, 96]))
  }

  /// Whether there is anything to see. Spaces alone could not be found again.
  var isVisible: Bool { text.contains { !$0.isWhitespace } }

  var font: CTFont { Lettering.font(size: style.thickness) }

  /// From one line to the next. The same for all, also for one with an emoji, so the lines do not
  /// move while the user types.
  static func lineHeight(of font: CTFont) -> CGFloat {
    (CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font)).rounded(.up)
  }

  private var lines: [CTLine] {
    let font = font
    return text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
      .map { Lettering.line(String($0), font: font, color: style.color) }
  }

  var box: CGRect { box(of: lines) }

  private func box(of lines: [CTLine]) -> CGRect {
    let width = lines.map(\.width).max() ?? 0
    return CGRect(
      x: origin.x, y: origin.y, width: max(1, width.rounded(.up)),
      height: Self.lineHeight(of: font) * CGFloat(lines.count))
  }

  /// Letters can leave their line, such as a capital with two accents.
  var bounds: CGRect {
    let lines = lines
    return zip(lines, starts(of: lines)).reduce(box(of: lines)) { area, line in
      let ink = line.0.inkBounds
      guard !ink.isNull, !ink.isInfinite else { return area }
      return area.union(
        CGRect(
          x: line.1.x + ink.minX, y: line.1.y - ink.maxY, width: ink.width, height: ink.height))
    }
    .insetBy(dx: -1, dy: -1)  // For the soft edges of the letters.
  }

  var selectionFrame: CGRect? { box }

  /// Where the baseline of each line begins.
  private func starts(of lines: [CTLine]) -> [CGPoint] {
    let font = font
    let height = Self.lineHeight(of: font)
    let ascent = (CTFontGetAscent(font) + CTFontGetLeading(font) / 2).rounded()
    return lines.indices.map {
      CGPoint(x: origin.x, y: origin.y + CGFloat($0) * height + ascent)
    }
  }

  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool {
    box.insetBy(dx: -tolerance, dy: -tolerance).contains(point)
  }

  func draw(on canvas: AnnotationCanvas) {
    let lines = lines
    for (line, start) in zip(lines, starts(of: lines)) { canvas.draw(line, at: start) }
  }
}

/// Chooses where to write: in the text under the pointer, or in a new one.
private struct TextPress: EditorDrag {
  private let content: EditorContent
  private let text: TextAnnotation

  init(_ press: EditorPress) {
    content = press.content
    let hit = content.annotation(at: press.point, tolerance: press.tolerance)
    if let hit = hit as? TextAnnotation {
      text = hit
    } else {
      // The pointer shows where the middle of the first line begins.
      let point = press.point.limited(to: content.crop)
      let height = TextAnnotation.lineHeight(of: Lettering.font(size: press.style.thickness))
      text = TextAnnotation(
        text: "", origin: CGPoint(x: point.x, y: point.y - height / 2).onWholePixels,
        style: press.style)
    }
  }

  var selection: AnnotationID? { text.id }
  var textToWrite: TextAnnotation? { text }

  func content(at point: CGPoint) -> EditorContent { content }
}

extension EditorTool {
  /// Writes.
  static let text = EditorTool(
    title: "Text", symbol: "textformat", key: "t", kind: TextAnnotation.self
  ) { SelectionDrag(handleAt: $0) ?? TextPress($0) }
}
