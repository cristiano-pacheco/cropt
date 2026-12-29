import CoreGraphics

/// How large a mark is, compared with others of its kind on the same image.
public enum MarkStep: String, CaseIterable, Codable, Sendable {
  case extraSmall, small, medium, large, extraLarge

  /// The name the user reads.
  public var title: String {
    switch self {
    case .extraSmall: "Extra small"
    case .small: "Small"
    case .medium: "Medium"
    case .large: "Large"
    case .extraLarge: "Extra large"
    }
  }

  fileprivate var factor: CGFloat {
    switch self {
    case .extraSmall: 0.5
    case .small: 0.75
    case .medium: 1
    case .large: 1.5
    case .extraLarge: 2.25
    }
  }
}

/// Turns a `MarkStep` into pixels, so marks look right on a small and on a large image.
struct MarkScale {
  /// What all sizes are multiples of, in pixels of the original image.
  let unit: CGFloat
  let pixelsPerPoint: CGFloat
  /// What all sizes are whole multiples of.
  private var grain: CGFloat = 1

  init(imageSize: CGSize, pixelsPerPoint: CGFloat) {
    let (width, height) = (imageSize.width, imageSize.height)
    // A very long side does not count in full: a tall Scrolling Capture is seen in parts.
    let side = (min(width, 2 * height) * min(height, 2 * width)).squareRoot() / pixelsPerPoint
    unit = max(1, (min(max(side / 150, 2.5), 7) * pixelsPerPoint).rounded())
    self.pixelsPerPoint = pixelsPerPoint
  }

  /// For the Board, whose images fill `boardSize`, in points. There is no upper limit, because a
  /// large Board is seen from further away. Sizes are whole points.
  init(boardSize: CGSize, pixelsPerPoint: CGFloat) {
    let side = (boardSize.width * boardSize.height).squareRoot()
    unit = max(1, (max(side / 220, 2.5) * pixelsPerPoint).rounded())
    self.pixelsPerPoint = pixelsPerPoint
    grain = pixelsPerPoint
  }

  /// The size of `kind` at `step`, in whole pixels.
  func pixels(_ step: MarkStep, of kind: any Annotation.Type) -> CGFloat {
    max(1, (kind.usualSize * unit * step.factor / grain).rounded() * grain)
  }

  /// The step that gives `pixels` for `kind`, or `nil` when none does.
  func step(_ pixels: CGFloat, of kind: any Annotation.Type) -> MarkStep? {
    MarkStep.allCases.last { self.pixels($0, of: kind) == pixels }
  }

  /// The name of a font size of `value` pixels, such as "18 pt".
  func pointTitle(_ value: CGFloat) -> String {
    let points = (value / pixelsPerPoint * 10).rounded() / 10
    return points == points.rounded() ? "\(Int(points)) pt" : "\(points) pt"
  }

  /// The font sizes to offer: the usual ones, and the one that new text starts with.
  func fontSizes(startingWith start: CGFloat) -> [StyleControls.Sizes.Option] {
    let usual = ([12, 14, 18, 24, 36, 48, 72] as [CGFloat]).map { ($0 * pixelsPerPoint).rounded() }
    return Set(usual + [start]).sorted().map {
      StyleControls.Sizes.Option(title: pointTitle($0), value: $0)
    }
  }

  /// The sizes to offer for `kind`, from small to large. On a small image two steps can be the same
  /// number of pixels, and then only the larger step is there.
  func sizes(of kind: any Annotation.Type) -> [StyleControls.Sizes.Option] {
    MarkStep.allCases.reduce(into: []) { sizes, step in
      let pixels = pixels(step, of: kind)
      if sizes.last?.value == pixels { sizes.removeLast() }
      sizes.append(StyleControls.Sizes.Option(title: step.title, value: pixels))
    }
  }
}
