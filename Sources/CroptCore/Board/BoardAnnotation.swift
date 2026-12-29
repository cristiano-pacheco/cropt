import CoreGraphics

/// An Annotation on the Board, and what it belongs to.
struct BoardAnnotation: Sendable {
  /// What an Annotation follows when the user moves, resizes or deletes something.
  enum Owner: Hashable, Sendable {
    /// Its positions are in pixels of that image, as in the Editor.
    case image(BoardImage.ID)
  }

  /// In the measures of its owner.
  var annotation: any Annotation
  var owner: Owner

  func isSame(as other: Self) -> Bool {
    owner == other.owner && annotation.isEqual(to: other.annotation)
  }
}

/// The surface that the tools draw on. All Annotations of the Board are on it together, whatever
/// they belong to.
///
/// It has 2 pixels for each point of the Board. The Board has no edges, but a surface does, so it
/// begins far away to the left and above.
enum BoardSurface {
  static let pixelsPerPoint: CGFloat = 2
  private static let start: CGFloat = 50_000
  static let size = CGSize(width: 200_000, height: 200_000)

  /// Where a place on the Board is on the surface.
  static let fromBoard = CGAffineTransform(
    a: pixelsPerPoint, b: 0, c: 0, d: pixelsPerPoint, tx: start * pixelsPerPoint,
    ty: start * pixelsPerPoint)
  /// Where a place on the surface is on the Board.
  static let toBoard = fromBoard.inverted()
}

extension BoardImage {
  /// From the pixels of this image to the surface.
  fileprivate var toSurface: CGAffineTransform {
    let crop = image.content.crop
    let target = frame.applying(BoardSurface.fromBoard)
    let scale = target.width / crop.width
    return CGAffineTransform(
      a: scale, b: 0, c: 0, d: scale, tx: target.minX - crop.minX * scale,
      ty: target.minY - crop.minY * scale)
  }
}

extension Annotation {
  /// The same at another place and size. `transform` neither turns nor stretches.
  func placed(by transform: CGAffineTransform) -> any Annotation {
    var new = self
    let old = style.thickness
    let thickness = old * transform.a
    let whole = thickness.rounded()
    // A size that the user chose stays exactly that, so the bar still knows its name.
    new.style.thickness = abs(thickness - whole) < 0.01 ? whole : thickness
    new.style.leastOutline = style.leastOutline.map { $0 * transform.a }
    if var scaled = new as? any ScaledFromCorners {
      scaled.sizeChanged(from: old)
      scaled.anchors = anchors.map { $0.applying(transform) }
      return scaled
    }
    new.anchors = anchors.map { $0.applying(transform) }
    return new
  }

  /// Whether both are at the same place, although they may look different or say something else. The
  /// way to an owner and back can be off by a rounding error.
  fileprivate func isPlaced(as other: any Annotation) -> Bool {
    anchors.count == other.anchors.count
      && zip(anchors, other.anchors).allSatisfy {
        abs($0.x - $1.x) < 0.001 && abs($0.y - $1.y) < 0.001
      }
  }

  /// What the user sees as its place, without a shadow.
  fileprivate var area: CGRect { selectionFrame ?? bounds }
}

/// Annotations and their owners.
extension BoardContent {
  /// All Annotations on the surface, for the tools.
  var annotationsOnSurface: [any Annotation] { annotations.map(onSurface) }

  private func onSurface(_ one: BoardAnnotation) -> any Annotation {
    guard let image = image(one.owner) else { return one.annotation }
    return one.annotation.placed(by: image.toSurface)
  }

  private func image(_ owner: BoardAnnotation.Owner) -> BoardImage? {
    switch owner {
    case .image(let id): images.first { $0.id == id }
    }
  }

  /// The Annotation with this `id` in the measures of its owner, and the way from there to the
  /// Board.
  func inOwnMeasures(_ id: AnnotationID) -> (
    annotation: any Annotation, toBoard: CGAffineTransform
  )? {
    guard let one = annotations.first(where: { $0.annotation.id == id }) else { return nil }
    let toSurface = image(one.owner)?.toSurface ?? .identity
    return (one.annotation, toSurface.concatenating(BoardSurface.toBoard))
  }

  /// The Annotations that belong to this image, from bottom to top.
  func annotations(of image: BoardImage.ID) -> [any Annotation] {
    annotations.filter { $0.owner == .image(image) }.map(\.annotation)
  }

  /// What the Annotations cover, in points of the Board. Null when there is none.
  var annotationBounds: CGRect {
    annotationsOnSurface.reduce(CGRect.null) {
      $0.union($1.area.applying(BoardSurface.toBoard))
    }
  }

  /// The topmost Annotation at `point` of the surface. An image covers those of the images behind
  /// it.
  func annotation(at point: CGPoint, tolerance: CGFloat) -> AnnotationID? {
    let place = point.applying(BoardSurface.toBoard)
    for image in images.reversed() {
      let hit = annotations.last {
        $0.owner == .image(image.id) && onSurface($0).contains(point, tolerance: tolerance)
      }
      if let hit { return hit.annotation.id }
      if image.frame.contains(place) { return nil }
    }
    return nil
  }

  /// Takes over what the tools made of the Annotations on the surface, and decides what each one
  /// belongs to. One that is not in `known` is new and belongs to `start`, where the user began to
  /// draw it. A copy that is over no image belongs to the same one as `source`.
  ///
  /// Only another place can change the owner. Another colour or other words do not.
  mutating func adopt(
    _ surface: [any Annotation], known: Set<AnnotationID>, start: BoardImage.ID?,
    source: AnnotationID?
  ) {
    let old = Dictionary(
      annotations.map { ($0.annotation.id, $0) }, uniquingKeysWith: { first, _ in first })
    let sourceOwner = source.flatMap { old[$0]?.owner }
    annotations = surface.compactMap { annotation in
      let before = old[annotation.id]
      if let before {
        let shown = onSurface(before)
        if shown.isEqual(to: annotation) { return before }
        if shown.isPlaced(as: annotation) { return owned(annotation, by: before.owner) }
      }
      let begun = known.contains(annotation.id) ? nil : start.map(BoardAnnotation.Owner.image)
      let owner =
        begun ?? owner(at: annotation) ?? before?.owner
        ?? sourceOwner
      return owner.flatMap { owned(annotation, by: $0) }
    }
  }

  private func owned(
    _ annotation: any Annotation, by owner: BoardAnnotation.Owner
  ) -> BoardAnnotation? {
    guard let image = image(owner) else { return nil }
    return BoardAnnotation(
      annotation: annotation.placed(by: image.toSurface.inverted()), owner: owner)
  }

  /// The image that this Annotation of the surface lies on, or `nil` when it is over none.
  private func owner(at annotation: any Annotation) -> BoardAnnotation.Owner? {
    if annotation is any LineShaped {
      // An arrow is about what it starts from or points at, not about what it crosses.
      let ends = annotation.anchors.map { $0.applying(BoardSurface.toBoard) }
      if let image = ends.lazy.compactMap({ self.image(at: $0) }).first { return .image(image.id) }
    }
    let area = annotation.area.applying(BoardSurface.toBoard)
    func cover(_ image: BoardImage) -> CGFloat {
      let common = image.frame.intersection(area)
      // A straight line has no area, but still covers something.
      return common.isNull ? 0 : max(common.width, 0.01) * max(common.height, 0.01)
    }
    // From the top, so of two that it covers alike it gets the one the user sees.
    let most = images.reversed().max { cover($0) < cover($1) }
    return most.flatMap { cover($0) > 0 ? .image($0.id) : nil }
  }

  /// Gives each copy of an image copies of its Annotations. `copies` has the new ID for each old
  /// one.
  mutating func copyAnnotations(to copies: [BoardImage.ID: BoardImage.ID]) {
    annotations += annotations.compactMap { one in
      guard case .image(let id) = one.owner, let copy = copies[id] else { return nil }
      var new = one
      new.annotation.id = AnnotationID()
      new.owner = .image(copy)
      return new
    }
  }
}
