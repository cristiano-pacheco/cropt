import CoreGraphics
import CoreText
import Foundation

/// The letters of text and Counters.
enum Lettering {
  /// The font of macOS, in bold so it can be read on any image. `size` is in pixels of the image.
  static func font(size: CGFloat) -> CTFont {
    CTFontCreateUIFontForLanguage(.emphasizedSystem, size, nil)
      ?? CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
  }

  /// Sets `text`, which has no line breaks, in one line.
  static func line(_ text: String, font: CTFont, color: AnnotationColor) -> CTLine {
    let attributes: [NSAttributedString.Key: Any] = [
      kCTFontAttributeName as NSAttributedString.Key: font,
      kCTForegroundColorAttributeName as NSAttributedString.Key: color.cgColor,
    ]
    return CTLineCreateWithAttributedString(
      NSAttributedString(string: text, attributes: attributes))
  }
}

extension CTLine {
  /// How far the next letter would be from the start.
  var width: CGFloat { CTLineGetBoundsWithOptions(self, []).width }

  /// What its letters cover when it starts at zero. Here, y grows upwards from the baseline.
  var inkBounds: CGRect { CTLineGetBoundsWithOptions(self, .useGlyphPathBounds) }
}

extension AnnotationCanvas {
  /// Draws `line` upright. `start` is where its baseline begins.
  func draw(_ line: CTLine, at start: CGPoint) {
    context.saveGState()
    defer { context.restoreGState() }
    // The window and the Export would smooth letters differently, and place them on whole pixels of
    // their own.
    context.setShouldSmoothFonts(false)
    context.setAllowsFontSubpixelQuantization(false)
    context.setShouldSubpixelQuantizeFonts(false)
    context.setShouldSubpixelPositionFonts(true)
    // Emoji are images, which the Editor would otherwise enlarge as squares.
    context.interpolationQuality = .high
    context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    context.textPosition = start
    CTLineDraw(line, context)
  }
}
