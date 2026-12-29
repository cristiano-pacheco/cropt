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

  /// The same for an image on the Board. Its corners are round, with a radius in the units of
  /// `context`, and Annotations may reach beyond it.
  func draw(in area: CGRect, cornerRadius: CGFloat, on context: CGContext) -> Bool {
    renderer.draw(content, in: area, on: context, cornerRadius: cornerRadius)
  }

  /// A picture of only the Annotation with this `id`, for a layer above the image, with about
  /// `scale` pixels for each pixel of the image. `cornerRadius` is in pixels of the image. Returns
  /// `nil` when there is nothing to see, or no memory for it.
  public func picture(
    of id: AnnotationID, scale: CGFloat, cornerRadius: CGFloat
  ) -> AnnotationPicture? {
    content.annotations.firstIndex { $0.id == id }.flatMap {
      renderer.picture(of: $0, in: content, scale: scale, cornerRadius: cornerRadius)
    }
  }

  /// Whether `picture` would draw the Annotation with this `id` in `other` as it does here.
  public func hasSamePicture(of id: AnnotationID, as other: AnnotatedImage) -> Bool {
    guard let index = content.annotations.firstIndex(where: { $0.id == id }),
      let otherIndex = other.content.annotations.firstIndex(where: { $0.id == id })
    else { return false }
    let annotation = content.annotations[index]
    // These draw with what is beneath them.
    if annotation.isSeeThrough || annotation.staysInImage {
      return Array(content.annotations[...index])
        .isEqual(to: Array(other.content.annotations[...otherIndex]))
        && content.counterNumbers == other.content.counterNumbers
    }
    return annotation.isEqual(to: other.content.annotations[otherIndex])
      && content.counterNumbers[id] == other.content.counterNumbers[id]
  }

  /// The flat image to export, with one pixel for each pixel of the original image.
  func flatImage() -> CGImage? {
    renderer.flatImage(of: content)
  }
}

/// What one Annotation looks like, and where that is.
public struct AnnotationPicture: Sendable {
  /// The picture.
  public let image: CGImage
  /// What it covers, in pixels of the image.
  public let area: CGRect
}

extension AnnotatedImage: Equatable {
  /// Whether both give the same flat image, from the same pixels in memory.
  public static func == (one: AnnotatedImage, other: AnnotatedImage) -> Bool {
    one.renderer.levels.full === other.renderer.levels.full
      && one.pixelsPerPoint == other.pixelsPerPoint && one.redactionKey == other.redactionKey
      && one.content.looksSame(as: other.content)
  }
}
