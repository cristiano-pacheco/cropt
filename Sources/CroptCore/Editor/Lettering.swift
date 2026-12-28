import AppKit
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

  /// The font for code. Every letter is equally wide.
  static func codeFont(size: CGFloat) -> CTFont {
    NSFont.monospacedSystemFont(ofSize: size, weight: .semibold) as CTFont
  }

  /// Sets `text`, which has no line breaks, in one line.
  static func line(_ text: String, font: CTFont, color: AnnotationColor) -> CTLine {
    CTLineCreateWithAttributedString(attributed(text, font: font, color: color))
  }

  /// Sets `text`, which has no line breaks, in as many lines as it needs to stay within `limit`. A
  /// line ends after a word. Only a word that is too long for a line is divided.
  static func lines(
    _ text: String, font: CTFont, color: AnnotationColor, limit: CGFloat?
  ) -> [CTLine] {
    guard let limit else { return [line(text, font: font, color: color)] }
    let letters = attributed(text, font: font, color: color)
    let setter = CTTypesetterCreateWithAttributedString(letters)
    var lines: [CTLine] = []
    var start = 0
    repeat {
      let count = max(
        CTTypesetterSuggestLineBreak(setter, start, limit), min(1, letters.length - start))
      lines.append(CTTypesetterCreateLine(setter, CFRange(location: start, length: count)))
      start += count
    } while start < letters.length
    return lines
  }

  private static func attributed(
    _ text: String, font: CTFont, color: AnnotationColor
  ) -> NSAttributedString {
    let attributes: [NSAttributedString.Key: Any] = [
      kCTFontAttributeName as NSAttributedString.Key: font,
      kCTForegroundColorAttributeName as NSAttributedString.Key: color.cgColor,
    ]
    return NSAttributedString(string: text, attributes: attributes)
  }
}

extension CTLine {
  /// How far the next letter would be from the start.
  var width: CGFloat { CTLineGetBoundsWithOptions(self, []).width }

  /// What its letters cover when it starts at zero. Here, y grows upwards from the baseline.
  var inkBounds: CGRect { CTLineGetBoundsWithOptions(self, .useGlyphPathBounds) }
}

extension CTLine {
  /// The outlines of its letters when it starts at `start`, with y growing downwards. An emoji is an
  /// image and has none.
  func outlines(at start: CGPoint) -> CGPath {
    let path = CGMutablePath()
    for run in CTLineGetGlyphRuns(self) as? [CTRun] ?? [] {
      let attributes = CTRunGetAttributes(run) as NSDictionary
      guard let font = attributes[kCTFontAttributeName] as? NSFont else { continue }
      let count = CTRunGetGlyphCount(run)
      var glyphs = [CGGlyph](repeating: 0, count: count)
      var positions = [CGPoint](repeating: .zero, count: count)
      unsafe CTRunGetGlyphs(run, CFRange(), &glyphs)
      unsafe CTRunGetPositions(run, CFRange(), &positions)
      for (glyph, position) in zip(glyphs, positions) {
        guard let letter = CTFontCreatePathForGlyph(font as CTFont, glyph, nil) else {
          continue
        }
        path.addPath(
          letter,
          transform: CGAffineTransform(
            a: 1, b: 0, c: 0, d: -1, tx: start.x + position.x, ty: start.y - position.y))
      }
    }
    return path
  }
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
