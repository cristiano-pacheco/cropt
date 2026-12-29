import CoreGraphics

/// A broad line drawn by hand that tints what is beneath it and keeps text legible.
///
/// It draws twice. The first time darkens light places a little, so white paper gets the colour and
/// dark text stays dark. The second time only lightens what is darker than a faint tint, so a dark
/// window gets the colour too and light text stays light.
struct HighlighterAnnotation: Freehand {
  var id = AnnotationID()
  var points: [CGPoint]
  var style: AnnotationStyle
  var staysInImage: Bool { true }

  static var controls: StyleControls {
    StyleControls(hasColor: true, sizes: StyleControls.Sizes(title: "Thickness"))
  }
  static var usualSize: CGFloat { 3 }
  static var ownColor: AnnotationColor? { .yellow }

  /// How much of the colour light places get. With more, dark grey text would be hard to read.
  private static let strengthOnLight = 0.33
  /// The same for dark places. With less, the colour could hardly be seen there.
  private static let strengthOnDark = 0.3

  func draw(on canvas: AnnotationCanvas) {
    let context = canvas.context
    let color = style.color
    func tint(_ mode: CGBlendMode, _ part: (Double) -> Double) {
      context.setBlendMode(mode)
      // The layer puts the finished stroke on the image at once, so it is no darker where it
      // crosses itself.
      context.beginTransparencyLayer(
        in: bounds.intersection(context.boundingBoxOfClipPath), auxiliaryInfo: nil)
      paint(
        AnnotationColor(red: part(color.red), green: part(color.green), blue: part(color.blue)),
        in: context)
      context.endTransparencyLayer()
    }
    tint(.multiply) { 1 - Self.strengthOnLight * (1 - $0) }
    tint(.lighten) { Self.strengthOnDark * $0 }
  }
}

extension EditorTool {
  /// Highlights text.
  static let highlighter = freehand(
    HighlighterAnnotation.self, title: "Highlighter", symbol: "highlighter", key: "h")
}
