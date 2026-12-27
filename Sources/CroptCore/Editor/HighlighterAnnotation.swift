import CoreGraphics

/// A broad line drawn by hand that tints what is beneath it and keeps text legible.
///
/// It draws twice. The first time only darkens light places, so white paper gets the colour and dark
/// text stays dark. The second time only lightens dark places, so a dark window gets the colour too
/// and light text stays light. Neither can swap what is lighter and what is darker.
struct HighlighterAnnotation: Freehand {
  let id = AnnotationID()
  var points: [CGPoint]
  var style: AnnotationStyle

  static var controls: StyleControls {
    StyleControls(
      hasColor: true, sizes: StyleControls.Sizes(title: "Thickness", values: [12, 20, 28, 40, 60]))
  }
  static var ownStyle: AnnotationStyle? { AnnotationStyle(color: .yellow, thickness: 28) }

  /// How much of the colour light places get. With more, black text under black or red would be hard
  /// to read.
  private static let strengthOnLight = 0.5
  /// The same for dark places. With more, white text under yellow would be.
  private static let strengthOnDark = 0.25

  func draw(on canvas: AnnotationCanvas) {
    let context = canvas.context
    let color = style.color
    func tint(_ mode: CGBlendMode, _ part: (Double) -> Double) {
      context.setBlendMode(mode)
      // The layer puts the finished stroke on the image at once, so it is no darker where it crosses
      // itself.
      context.beginTransparencyLayer(
        in: bounds.intersection(context.boundingBoxOfClipPath), auxiliaryInfo: nil)
      paint(
        AnnotationColor(red: part(color.red), green: part(color.green), blue: part(color.blue)),
        in: context)
      context.endTransparencyLayer()
    }
    tint(.multiply) { 1 - Self.strengthOnLight * (1 - $0) }
    tint(.screen) { Self.strengthOnDark * $0 }
  }
}

extension EditorTool {
  /// Highlights text.
  static let highlighter = freehand(
    HighlighterAnnotation.self, title: "Highlighter", symbol: "highlighter", key: "h")
}
