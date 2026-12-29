import CoreGraphics

/// An image with its crop, its Annotations and the randomness of its Redactions: all that is needed
/// to draw it, without an Editor.
///
/// Copies share the pixels.
public struct AnnotatedImage: Sendable {
  /// The crop and the Annotations, in pixels of the original image.
  public internal(set) var content: EditorContent
  /// Draws the image.
  let renderer: EditorRenderer
  let pixelsPerPoint: CGFloat
  /// Stays the same as long as Cropt has the image. docs/redaction.md says why.
  let redactionKey: RedactionKey

  /// Without `content`, the whole image and no Annotations.
  init(
    _ levels: ImageLevels, pixelsPerPoint: CGFloat, key: RedactionKey = RedactionKey(),
    content: EditorContent? = nil
  ) {
    self.content = content ?? EditorContent(crop: CGRect(origin: .zero, size: levels.size))
    renderer = EditorRenderer(levels, pixelsPerPoint: pixelsPerPoint, key: key)
    self.pixelsPerPoint = pixelsPerPoint
    redactionKey = key
  }

  /// Draws what the crop keeps so that it fills `area`, at any place and scale. The y of `context`
  /// must grow downwards. Returns `false`, and draws nothing, when there is not enough memory.
  public func draw(in area: CGRect, on context: CGContext) -> Bool {
    renderer.draw(content, in: area, on: context)
  }

  /// The flat image to export, with one pixel for each pixel of the original image.
  func flatImage() -> CGImage? {
    renderer.flatImage(of: content)
  }
}

extension AnnotatedImage: Equatable {
  /// Whether both give the same flat image, from the same pixels in memory.
  public static func == (one: AnnotatedImage, other: AnnotatedImage) -> Bool {
    one.renderer.levels.full === other.renderer.levels.full
      && one.pixelsPerPoint == other.pixelsPerPoint && one.redactionKey == other.redactionKey
      && one.content.looksSame(as: other.content)
  }
}
