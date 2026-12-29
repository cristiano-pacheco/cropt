import CoreGraphics
import CoreText

/// What the user wrote on the image. A line that would leave the image goes on in the next one.
struct TextAnnotation: ScaledFromCorners {
  var id = AnnotationID()
  var text: String
  /// Where its letters begin, at the top left corner of the first line. A box around them reaches
  /// further, so the letters stay where they are when the user chooses another look.
  var start: CGPoint
  /// `thickness` is the size of the font.
  var style: AnnotationStyle
  /// How wide a line of letters can be, or `nil` when only the user ends lines.
  var lineLimit: CGFloat?

  static let sizeLimits: ClosedRange<CGFloat> = 8...512

  var anchors: [CGPoint] {
    get { [start] }
    set { start = newValue[0] }
  }

  static var usualSize: CGFloat { 3.6 }
  /// Black on a white box can be read on any image.
  static var ownColor: AnnotationColor? { .black }
  static var controls: StyleControls {
    StyleControls(hasColor: true, sizes: StyleControls.Sizes(title: "Font size", isText: true))
      .with(.textStyle)
  }

  static func example(in box: CGRect, style: AnnotationStyle) -> (any Annotation)? {
    var style = style
    style.thickness = (0.95 * box.height).rounded()
    // The edge and the shadow are what tells one look from another.
    style.leastOutline = 0.5
    let isWide = box.width > 1.5 * box.height
    var text = TextAnnotation(text: isWide ? "Aa" : "A", start: box.origin, style: style)
    let size = text.letterBox.size
    // All begin at the same place in a list.
    text.start = CGPoint(
      x: isWide ? box.minX + 6 : box.midX - size.width / 2, y: box.midY - size.height / 2)
    return text
  }

  /// Whether there is anything to see. Spaces alone could not be found again.
  var isVisible: Bool { text.contains { !$0.isWhitespace } }

  var font: CTFont { Self.font(for: style) }

  static func font(for style: AnnotationStyle) -> CTFont {
    style[.textStyle] == .codeLabel
      ? Lettering.codeFont(size: style.thickness) : Lettering.font(size: style.thickness)
  }

  /// The colour of the box that the letters lie on, or `nil` without a box.
  private var boxColor: AnnotationColor? {
    switch style[.textStyle] {
    case .whiteLabel: .white
    case .label, .codeLabel: style.color
    default: nil
    }
  }

  private var hasBox: Bool { boxColor != nil }

  /// The colour of the letters.
  var letterColor: AnnotationColor {
    [.label, .codeLabel].contains(style[.textStyle]) ? style.color.contrasting : style.color
  }

  /// What is around the letters: a shadow below a box, an edge around outlined letters, or `nil`.
  private var outline: MarkOutline? {
    let unit = style.thickness / 3
    if hasBox { return MarkOutline(of: style, unit: unit, edge: 0) }
    guard style[.textStyle] == .outlinedLetters else { return nil }
    // Wider than on other marks, because letters are thin.
    return MarkOutline(of: style, unit: unit, edge: 0.24)
  }

  /// From one line to the next. The same for all, also for one with an emoji, so the lines do not
  /// move while the user types.
  static func lineHeight(of font: CTFont) -> CGFloat {
    (CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font)).rounded(.up)
  }

  private var lines: [CTLine] {
    let font = font
    return text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
      .flatMap {
        Lettering.lines(String($0), font: font, color: letterColor, limit: lineLimit)
      }
  }

  /// The lines of text, without the box around them.
  var letterBox: CGRect { letterBox(of: lines) }

  private func letterBox(of lines: [CTLine]) -> CGRect {
    // The spaces at the end of a line can go beyond the limit.
    let width = min(lines.map(\.width).max() ?? 0, lineLimit ?? .infinity)
    return CGRect(
      x: start.x, y: start.y, width: max(1, width.rounded(.up)),
      height: Self.lineHeight(of: font) * CGFloat(lines.count))
  }

  var box: CGRect { box(around: letterBox) }

  private func box(around letters: CGRect) -> CGRect {
    guard hasBox else { return letters }
    return letters.insetBy(dx: -margin, dy: -(0.12 * style.thickness).rounded())
  }

  /// From the letters to the side of their box.
  var margin: CGFloat { hasBox ? (0.35 * style.thickness).rounded() : 0 }

  var origin: CGPoint {
    get { box.origin }
    set {
      let old = box.origin
      start = CGPoint(x: start.x + newValue.x - old.x, y: start.y + newValue.y - old.y)
    }
  }

  /// Letters can leave their line, such as a capital with two accents.
  var bounds: CGRect {
    let lines = lines
    let area = zip(lines, starts(of: lines)).reduce(box(around: letterBox(of: lines))) {
      area, line in
      let ink = line.0.inkBounds
      guard !ink.isNull, !ink.isInfinite else { return area }
      return area.union(
        CGRect(
          x: line.1.x + ink.minX, y: line.1.y - ink.maxY, width: ink.width, height: ink.height))
    }
    // One more for the soft edges of the letters.
    return outline?.bounds(around: area) ?? area.insetBy(dx: -1, dy: -1)
  }

  var selectionFrame: CGRect? { box }

  /// Larger letters need longer lines, so the same words stay in each line.
  mutating func sizeChanged(from old: CGFloat) {
    lineLimit = lineLimit.map { $0 * style.thickness / old }
  }

  /// Where the baseline of each line begins.
  private func starts(of lines: [CTLine]) -> [CGPoint] {
    let font = font
    let height = Self.lineHeight(of: font)
    let ascent = (CTFontGetAscent(font) + CTFontGetLeading(font) / 2).rounded()
    return lines.indices.map {
      CGPoint(x: start.x, y: start.y + CGFloat($0) * height + ascent)
    }
  }

  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool {
    box.insetBy(dx: -tolerance, dy: -tolerance).contains(point)
  }

  func draw(on canvas: AnnotationCanvas) {
    let lines = lines
    let starts = starts(of: lines)
    let context = canvas.context
    context.saveGState()
    outline?.prepare(canvas)
    if let boxColor {
      let radius = 0.25 * style.thickness
      context.setFillColor(boxColor.cgColor)
      let path = CGMutablePath()
      path.addRoundedRect(in: box, cornerWidth: radius, cornerHeight: radius)
      context.addPath(path)
      context.fillPath()
    } else if let outline {
      let letters = CGMutablePath()
      for (line, start) in zip(lines, starts) { letters.addPath(line.outlines(at: start)) }
      context.setLineWidth(2 * outline.width)
      context.setLineJoin(.round)
      context.addPath(letters)
      context.strokePath()
    }
    context.restoreGState()
    for (line, start) in zip(lines, starts) { canvas.draw(line, at: start) }
  }
}

extension AnnotationChoice {
  /// What makes a text stand out.
  public static let textStyle = AnnotationChoice(
    title: "Text style", standard: .plainLetters,
    others: [.whiteLabel, .label, .outlinedLetters, .codeLabel])
}

extension AnnotationChoice.Option {
  /// Letters of the colour on a white box.
  public static let whiteLabel = Self(title: "White label", symbol: "character.textbox")
  /// Black or white letters on a box of the colour.
  public static let label = Self(title: "Label", symbol: "a.square.fill")
  /// Letters of the colour with a thin edge.
  public static let outlinedLetters = Self(title: "Outlined", symbol: "a.square")
  /// Only letters of the colour.
  public static let plainLetters = Self(title: "Plain", symbol: "character")
  /// A label whose letters are all equally wide, for code.
  public static let codeLabel = Self(
    title: "Code label", symbol: "chevron.left.forwardslash.chevron.right")
}

/// Chooses where to write: in the text under the pointer, or in a new one. The selected text can also
/// be moved.
private struct TextPress: EditorDrag {
  private let content: EditorContent
  private let text: TextAnnotation
  /// Moves the text when this is a drag and not a click.
  private var move: SelectionDrag?

  static func start(_ press: EditorPress) -> any EditorDrag {
    let drag = SelectionDrag(selectedAt: press)
    if let drag, drag.isResizing { return drag }
    return TextPress(press, moving: drag)
  }

  private init(_ press: EditorPress, moving move: SelectionDrag?) {
    content = press.content
    self.move = move
    let hit = content.annotation(at: press.point, tolerance: press.tolerance)
    if move != nil, let selected = press.selected as? TextAnnotation {
      text = selected
    } else if let hit = hit as? TextAnnotation {
      text = hit
    } else {
      // The pointer shows where the middle of the first line begins.
      let point = press.point.limited(to: content.crop)
      let height = TextAnnotation.lineHeight(of: TextAnnotation.font(for: press.style))
      text = TextAnnotation(
        text: "", start: CGPoint(x: point.x, y: point.y - height / 2).onWholePixels,
        style: press.style)
    }
  }

  var selection: AnnotationID? { move?.selection ?? text.id }
  var textToWrite: TextAnnotation? { move?.hasMoved == true ? nil : text }

  mutating func content(at point: CGPoint) -> EditorContent { content(at: point, with: []) }

  mutating func content(at point: CGPoint, with modifiers: DragModifiers) -> EditorContent {
    move?.content(at: point, with: modifiers) ?? content
  }
}

extension EditorTool {
  /// Writes.
  static let text = EditorTool(
    title: "Text", symbol: "textformat", key: "t", movesSelected: true, kind: TextAnnotation.self
  ) { TextPress.start($0) }
}
