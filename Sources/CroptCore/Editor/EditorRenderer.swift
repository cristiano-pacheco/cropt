import CoreGraphics

/// Draws a Capture with its crop and Annotations.
///
/// This is the only code that does. The Editor's window, the Export and `AnnotatedImage` all use it,
/// so the Export looks like what the user saw.
public struct EditorRenderer: Sendable {
  let levels: ImageLevels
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

  /// Draws all that the crop of `content` keeps, so that it fills `target`, at any place and scale.
  /// The y of `context` must grow downwards. Returns `false`, and draws nothing, when there is not
  /// enough memory.
  ///
  /// Scaling mixes neighbouring pixels, and so does an edge between two pixels. What is hidden or
  /// cut must not get into such a mix. So the crop, and everything up to the highest Annotation that
  /// hides, first become flat at the size of the original image. The Annotations above are drawn at
  /// the full resolution of `context`.
  ///
  /// With a `cornerRadius`, in the units of `context`, the corners are round and Annotations may
  /// reach beyond the image.
  func draw(
    _ content: EditorContent, in target: CGRect, on context: CGContext,
    cornerRadius: CGFloat? = nil
  ) -> Bool {
    let area = content.crop
    let cache = PixelCache()
    let flatCount = (content.annotations.lastIndex { $0.hidesBeneath } ?? -1) + 1
    let flat = image(
      of: content.annotations.prefix(flatCount), of: content, in: area, with: cache)
    guard let flat else { return false }
    context.saveGState()
    defer { context.restoreGState() }
    context.show(area, in: target)
    let radius = (cornerRadius ?? 0) * area.width / target.width
    context.saveGState()
    context.clip(to: area, cornerRadius: radius)
    setInterpolation(of: context, at: context.zoom)
    context.drawUpright(flat, in: area)
    context.restoreGState()
    if cornerRadius == nil {
      context.clip(to: area)
    } else {
      for index in 0..<flatCount where !content.annotations[index].staysInImage {
        drawOutside(index, of: content, cornerRadius: radius, on: context, with: cache)
      }
    }
    for index in content.annotations.indices.dropFirst(flatCount) {
      context.saveGState()
      if content.annotations[index].staysInImage { context.clip(to: area, cornerRadius: radius) }
      draw(
        content.annotations[index...index], of: content, in: context.boundingBoxOfClipPath,
        of: context, with: cache)
      context.restoreGState()
    }
    return true
  }

  /// Draws what an Annotation of the flat image shows beyond the crop. The round corners do not
  /// belong to the image, but nothing hidden may show there.
  private func drawOutside(
    _ index: Int, of content: EditorContent, cornerRadius: CGFloat, on context: CGContext,
    with cache: PixelCache
  ) {
    let area = content.crop
    guard !area.contains(content.annotations[index].bounds) else { return }
    context.saveGState()
    defer { context.restoreGState() }
    context.clip(outside: area, cornerRadius: cornerRadius)
    for later in content.annotations[(index + 1)...] where later.hidesBeneath {
      let hidden = later.area.intersection(area)
      if !hidden.isEmpty { context.clip(outside: hidden, cornerRadius: 0) }
    }
    draw(
      content.annotations[index...index], of: content, in: context.boundingBoxOfClipPath,
      of: context, with: cache)
  }

  /// A picture of only the Annotation at `index`. See `AnnotatedImage.picture`.
  func picture(
    of index: Int, in content: EditorContent, scale: CGFloat, cornerRadius: CGFloat
  ) -> AnnotationPicture? {
    let annotation = content.annotations[index]
    var area = annotation.bounds
    if annotation.staysInImage { area = area.intersection(content.crop) }
    guard !area.isEmpty else { return nil }
    area = area.integral
    return picture(showing: area, scale: scale) { context in
      let cache = PixelCache()
      if annotation.staysInImage {
        context.clip(to: content.crop, cornerRadius: cornerRadius)
        // It darkens what is beneath it, which a layer above cannot do. So it brings that along.
        draw(content.annotations[...index], of: content, showing: area, in: context, with: cache)
      } else {
        draw(content.annotations[index...index], of: content, in: area, of: context, with: cache)
      }
    }.map { AnnotationPicture(image: $0, area: area) }
  }

  /// A picture of `area`, with about `scale` pixels for each pixel of the image. `ground` is what
  /// lies beneath what `draw` draws. Without it the picture is transparent.
  func picture(
    showing area: CGRect, scale: CGFloat, on ground: CGColor? = nil, draw: (CGContext) -> Void
  ) -> CGImage? {
    // A larger picture than this costs more than its last bit of sharpness is worth.
    let scale = min(scale, 4096 / max(area.width, area.height))
    let width = max(1, Int((area.width * scale).rounded(.up)))
    let height = max(1, Int((area.height * scale).rounded(.up)))
    // Transparent, also when the image is not.
    guard let space = CGColorSpace(name: CGColorSpace.displayP3),
      let context = CGContext.canvas(
        width: width, height: height, in: space, layout: CGImageAlphaInfo.premultipliedLast.rawValue
      )
    else { return nil }
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    context.show(area, in: CGRect(x: 0, y: 0, width: width, height: height))
    if let ground {
      context.setFillColor(ground)
      context.fill(area)
    }
    draw(context)
    return context.makeImage()
  }

  /// The flat image to export.
  func flatImage(of content: EditorContent) -> CGImage? {
    image(of: content.annotations[...], of: content, in: content.crop, with: PixelCache())
  }

  /// Draws `annotation` alone, on nothing. One pixel of the image is one unit of `context`.
  func drawAlone(
    _ annotation: any Annotation, numbers: [AnnotationID: Int] = [:], in context: CGContext
  ) {
    annotation.draw(
      on: AnnotationCanvas(
        context: context, imageBounds: imageBounds, annotations: [annotation],
        counterNumbers: numbers, redactions: redactions, makePixelsBeneath: { _ in nil }))
  }

  /// A small picture of `area` of the image, for the Thumbnail. It never needs the flat image, so
  /// it is quick even for a large one, and it is made away from the main thread.
  @concurrent
  func preview(
    of content: EditorContent, showing area: CGRect, fitting limit: CGSize
  ) async -> CGImage? {
    let scale = min(1, limit.width / area.width, limit.height / area.height)
    let width = max(1, Int((area.width * scale).rounded()))
    let height = max(1, Int((area.height * scale).rounded()))
    guard let context = levels.makeSmallCanvas(width: width, height: height) else { return nil }
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    context.show(area, in: CGRect(x: 0, y: 0, width: width, height: height))
    draw(content, showing: area, in: context)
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
    let zoom = context.zoom
    setInterpolation(of: context, at: zoom)
    levels.draw(visible, in: context, zoom: zoom)
    draw(annotations, of: content, in: visible, of: context, with: cache)
  }

  /// Enlarged pixels stay sharp squares, so the user can see where each one ends.
  private func setInterpolation(of context: CGContext, at zoom: CGFloat) {
    context.interpolationQuality = zoom < 1 ? .medium : .none
  }

  /// Draws only `annotations`, which are a part of those of `content`, on what is there already.
  private func draw(
    _ annotations: ArraySlice<any Annotation>, of content: EditorContent, in visible: CGRect,
    of context: CGContext, with cache: PixelCache
  ) {
    for (index, annotation) in zip(annotations.indices, annotations)
    where annotation.bounds.intersects(visible) {
      context.saveGState()
      annotation.draw(
        on: AnnotationCanvas(
          context: context, imageBounds: imageBounds, annotations: content.annotations,
          counterNumbers: content.counterNumbers, redactions: redactions
        ) { pixels in
          cache.image(beneath: index, in: pixels) {
            image(of: content.annotations.prefix(index), of: content, in: pixels, with: cache)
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

extension CGContext {
  /// How many pixels of the context one unit has.
  fileprivate var zoom: CGFloat {
    let unit = convertToDeviceSpace(CGSize(width: 1, height: 1))
    return max(abs(unit.width), abs(unit.height))
  }

  /// Leaves everything outside `area` as it is, and also its corners.
  fileprivate func clip(to area: CGRect, cornerRadius: CGFloat) {
    let radius = min(cornerRadius, min(area.width, area.height) / 2)
    guard radius > 0 else { return clip(to: area) }
    addPath(
      unsafe CGPath(roundedRect: area, cornerWidth: radius, cornerHeight: radius, transform: nil))
    clip()
  }

  /// Leaves everything inside `area` as it is, but not its round corners.
  fileprivate func clip(outside area: CGRect, cornerRadius: CGFloat) {
    let radius = min(cornerRadius, min(area.width, area.height) / 2)
    addRect(boundingBoxOfClipPath.union(area).insetBy(dx: -1, dy: -1))
    addPath(
      unsafe CGPath(roundedRect: area, cornerWidth: radius, cornerHeight: radius, transform: nil))
    clip(using: .evenOdd)
  }

  /// Changes the units so that `area` fills `target`.
  fileprivate func show(_ area: CGRect, in target: CGRect) {
    translateBy(x: target.minX, y: target.minY)
    scaleBy(x: target.width / area.width, y: target.height / area.height)
    translateBy(x: -area.minX, y: -area.minY)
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
