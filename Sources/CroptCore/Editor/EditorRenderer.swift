import CoreGraphics

/// Draws a Capture with its crop and Annotations.
///
/// This is the only code that does. The Editor's window and the Export both use it, so the Export
/// looks like what the user saw.
public struct EditorRenderer: Sendable {
  private let levels: ImageLevels
  private let redactions: RedactionColors

  init(_ levels: ImageLevels, pixelsPerPoint: CGFloat, key: RedactionKey = RedactionKey()) {
    self.levels = levels
    redactions = RedactionColors(pixelsPerPoint: pixelsPerPoint, key: key)
  }

  /// The whole original image, from its top left corner, in pixels.
  public var imageBounds: CGRect {
    CGRect(origin: .zero, size: levels.size)
  }

  /// Draws `area` of `content`, which is in pixels of the original image.
  ///
  /// `context` must have one unit for each pixel of the original image, and its y must grow
  /// downwards. Its scale is the zoom. Only what is inside its clip is drawn.
  public func draw(_ content: EditorContent, showing area: CGRect, in context: CGContext) {
    draw(content.annotations[...], of: content, showing: area, in: context, with: PixelCache())
  }

  /// The flat image to export.
  func flatImage(of content: EditorContent) -> CGImage? {
    image(of: content.annotations[...], of: content, in: content.crop, with: PixelCache())
  }

  /// Draws `annotation` alone, on nothing. One pixel of the image is one unit of `context`.
  func drawExample(_ annotation: any Annotation, in context: CGContext) {
    annotation.draw(
      on: AnnotationCanvas(
        context: context, imageBounds: imageBounds, annotations: [annotation],
        redactions: redactions, makePixelsBeneath: { _ in nil }))
  }

  /// A small picture of the same image, for the Thumbnail. It never needs the flat image, so it is
  /// quick even for a large one, and it is made away from the main thread.
  @concurrent
  func preview(of content: EditorContent, fitting limit: CGSize) async -> CGImage? {
    let scale = min(1, limit.width / content.crop.width, limit.height / content.crop.height)
    let width = max(1, Int((content.crop.width * scale).rounded()))
    let height = max(1, Int((content.crop.height * scale).rounded()))
    guard let context = levels.makeSmallCanvas(width: width, height: height) else { return nil }
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(
      x: CGFloat(width) / content.crop.width, y: -CGFloat(height) / content.crop.height)
    context.translateBy(x: -content.crop.minX, y: -content.crop.minY)
    draw(content, showing: content.crop, in: context)
    return context.makeImage()
  }

  /// `annotations` are the lowest ones of `content`, or all of them.
  private func draw(
    _ annotations: ArraySlice<any Annotation>, of content: EditorContent, showing area: CGRect,
    in context: CGContext, with cache: PixelCache
  ) {
    context.saveGState()
    defer { context.restoreGState() }
    context.clip(to: area)
    let visible = context.boundingBoxOfClipPath
    guard !visible.isEmpty else { return }
    let unit = context.convertToDeviceSpace(CGSize(width: 1, height: 1))
    let zoom = max(abs(unit.width), abs(unit.height))
    // Enlarged pixels stay sharp squares, so the user can see where each one ends.
    context.interpolationQuality = zoom < 1 ? .medium : .none
    levels.draw(visible, in: context, zoom: zoom)

    for (index, annotation) in annotations.enumerated()
    where annotation.bounds.intersects(visible) {
      context.saveGState()
      annotation.draw(
        on: AnnotationCanvas(
          context: context, imageBounds: imageBounds, annotations: content.annotations,
          redactions: redactions
        ) { pixels in
          cache.image(beneath: index, in: pixels) {
            image(of: annotations.prefix(index), of: content, in: pixels, with: cache)
          }
        })
      context.restoreGState()
    }
  }

  private func image(
    of annotations: ArraySlice<any Annotation>, of content: EditorContent, in area: CGRect,
    with cache: PixelCache
  ) -> CGImage? {
    guard area.width >= 1, area.height >= 1, let context = levels.makeContext(for: area) else {
      return nil
    }
    draw(annotations, of: content, showing: area, in: context, with: cache)
    return context.makeImage()
  }
}

/// Remembers what is beneath each Annotation during one drawing.
///
/// An Annotation that reads what is beneath it may lie on others that do the same. Without this,
/// each one would double the work.
private final class PixelCache {
  private struct Key: Hashable {
    let index: Int
    let area: CGRect
  }

  private var images: [Key: CGImage] = [:]

  func image(beneath index: Int, in area: CGRect, make: () -> CGImage?) -> CGImage? {
    let key = Key(index: index, area: area)
    if let image = images[key] { return image }
    let image = make()
    images[key] = image
    return image
  }
}
