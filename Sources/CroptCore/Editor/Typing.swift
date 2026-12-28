import CoreGraphics
import CoreText

/// The text the user is writing, for the view that takes the keys.
///
/// The Editor already draws the letters. So the view shows only the insertion point and what is
/// selected, and has to break lines and place letters as described here.
public struct TypingField {
  /// Stays the same while the user writes in the same text.
  public let id: AnnotationID
  /// What is written now.
  public let text: String
  /// The font, for a view in which one unit is one pixel of the image.
  public let font: CTFont
  /// How far each line is from the next, in pixels of the image.
  public let lineHeight: CGFloat
  /// Where the letters are, in pixels of the original image. A box around them is larger.
  public let box: CGRect
  /// Where a line goes on in the next one, in pixels from its start, or `nil` when only the user
  /// ends lines.
  public let lineLimit: CGFloat?
  /// The colour of the letters and the insertion point.
  public let color: AnnotationColor

  init(_ text: TextAnnotation) {
    id = text.id
    self.text = text.text
    font = text.font
    lineHeight = TextAnnotation.lineHeight(of: font)
    box = text.letterBox
    lineLimit = text.lineLimit
    // Before the first letter there is no box yet, and white could not be seen on a page.
    color = text.isVisible ? text.letterColor : text.style.color
  }

  /// Prepares text from another app: it keeps its lines, and loses what cannot be seen or placed.
  public static func cleaned(_ pasted: String) -> String {
    pasted.reduce(into: "") { result, character in
      if character.isNewline {
        result.append("\n")
      } else if character == "\t" {
        result.append("    ")
      } else if character.unicodeScalars.contains(where: {
        $0.properties.generalCategory != .control
      }) {
        result.append(character)
      }
    }
  }
}

/// One session of typing, from the click that starts it until the user does something else. The
/// Editor makes one undo step of it.
struct Typing {
  /// The content before the session.
  let before: EditorContent
  private(set) var text: TextAnnotation
  private let start: CGPoint
  private let area: CGRect
  /// Whether its lines follow the edge of the image. A text from before keeps its lines.
  private let isNew: Bool

  init(in text: TextAnnotation, of content: EditorContent) {
    before = content
    self.text = text
    start = text.start
    isNew = content.annotation(text.id) == nil
    area = isNew ? content.crop : content.crop.union(text.box)
    change { _ in }
  }

  /// Changes the text. At the right edge of the image it goes on in the next line. It moves back
  /// into the image when it grew past the lower edge, or when it began too close to the right one.
  mutating func change(_ body: (inout TextAnnotation) -> Void) {
    body(&text)
    text.start = start
    if isNew {
      let least = min(8 * text.style.thickness, area.width - 2 * text.margin)
      text.lineLimit = max(1, least, area.maxX - text.margin - start.x)
    }
    let box = text.box
    text.origin = CGPoint(
      x: max(area.minX, min(box.minX, area.maxX - box.width)),
      y: max(area.minY, min(box.minY, area.maxY - box.height)))
  }

  /// The content with what is written so far. A text without letters is not in it.
  var content: EditorContent {
    var content = before
    if !text.isVisible {
      content.annotations.removeAll { $0.id == text.id }
    } else if before.annotation(text.id) == nil {
      content.annotations.append(text)
    } else {
      content.replace(with: text)
    }
    return content
  }
}
