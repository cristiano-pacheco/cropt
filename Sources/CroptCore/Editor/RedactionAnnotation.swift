import CoreGraphics

/// Hides what is beneath it, for good, by pixelating or blurring.
///
/// What it draws is made only from `RedactionColors`. docs/redaction.md explains what that protects
/// against and what it does not.
struct RedactionAnnotation: BoxShaped {
  var id = AnnotationID()
  var box: CGRect
  var style: AnnotationStyle

  static let controls = StyleControls(
    choices: [.strength, .method],
    advice: StyleControls.Advice(
      text: "For passwords, use Filled Rectangle", tool: .filledRectangle))

  var hidesBeneath: Bool { true }

  func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool {
    box.insetBy(dx: -tolerance, dy: -tolerance).contains(point)
  }

  func draw(on canvas: AnnotationCanvas) {
    let context = canvas.context
    context.setBlendMode(.normal)
    context.setAlpha(1)
    context.clip(to: box)
    // Opaque and below everything else: if macOS cannot make the mosaic, nothing shows through.
    context.setFillColor(CGColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1))
    context.fill(box)

    let visible = context.boundingBoxOfClipPath.intersection(box)
    guard !visible.isEmpty,
      let mosaic = RedactionMosaic(of: self, showing: visible, on: canvas)
    else { return }
    let isBlurred = style[.method] == .blur
    guard let image = isBlurred ? mosaic.blurredImage() : mosaic.image() else { return }
    context.interpolationQuality = isBlurred ? .low : .none
    canvas.draw(image, in: mosaic.area)
  }
}

extension AnnotationChoice {
  /// How a Redaction hides.
  public static let method = AnnotationChoice(
    title: "Method", standard: .pixelate, others: [.blur])
  /// How coarse a Redaction is. The first option is the least there is.
  public static let strength = AnnotationChoice(
    title: "Strength", standard: .strong, others: [.stronger, .strongest], isSize: true)
}

extension AnnotationChoice.Option {
  /// Shows a mosaic.
  public static let pixelate = Self(title: "Pixelate", symbol: "squareshape.split.3x3")
  /// Shows soft patches of colour.
  public static let blur = Self(title: "Blur", symbol: "drop")

  /// The usual strength, and the least there is.
  public static let strong = Self(title: "Strong", symbol: "circle.grid.3x3.fill")
  /// Twice as coarse.
  public static let stronger = Self(title: "Stronger", symbol: "circle.grid.2x2.fill")
  /// Four times as coarse.
  public static let strongest = Self(title: "Strongest", symbol: "circle.fill")
}

extension EditorTool {
  /// Hides an area.
  static let redaction = drawing(
    RedactionAnnotation.self, title: "Redaction", symbol: "checkerboard.rectangle", key: "b")
}
