import CoreGraphics

/// Annotations and their owners.
extension BoardContent {
  /// How far a caption may be from an image to belong to it, in points of the Board.
  private static let captionDistance: CGFloat = 60

  // MARK: Where they are

  /// All Annotations on the surface, for the tools.
  var annotationsOnSurface: [any Annotation] { annotations.map(onSurface) }

  private func onSurface(_ one: BoardAnnotation) -> any Annotation {
    one.onSurface { id in toSurface(id) }
  }

  private func toSurface(_ id: BoardImage.ID) -> CGAffineTransform? {
    images.first { $0.id == id }.map {
      BoardSurface.fromImage($0.image.content.crop, at: $0.frame)
    }
  }

  /// The Annotation with this `id` in the measures it is drawn with, and the way from there to the
  /// Board.
  func inOwnMeasures(_ id: AnnotationID) -> (
    annotation: any Annotation, toBoard: CGAffineTransform
  )? {
    annotations.first { $0.annotation.id == id }?.asDrawn { toSurface($0) }
  }

  /// The Annotations drawn on this image, from bottom to top. `above` are those above all images.
  func annotations(
    of image: BoardImage.ID, without above: Set<AnnotationID>
  ) -> [any Annotation] {
    annotations.filter {
      $0.owner == .image(image) && !$0.isCut && !above.contains($0.annotation.id)
    }
    .map(\.annotation)
  }

  /// All Annotations in the measures of this image, also those that its crop took away.
  func allAnnotations(of image: BoardImage.ID) -> [any Annotation] {
    annotations.filter { $0.owner == .image(image) || $0.owner == .over(image) }.map(\.annotation)
  }

  /// One numbering for the whole Board. As in the Editor, a crop does not change it.
  var counterNumbers: [AnnotationID: Int] {
    let counters = annotations.map(\.annotation).filter { $0 is CounterAnnotation }
    return Dictionary(zip(counters.map(\.id), 1...), uniquingKeysWith: { first, _ in first })
  }

  /// What the Annotations cover, in points of the Board. Null when there is none.
  var annotationBounds: CGRect {
    annotations.filter { !$0.isCut }.reduce(CGRect.null) {
      $0.union(onSurface($1).area.applying(BoardSurface.toBoard))
    }
  }

  /// The Annotations that lie above all images: those that belong to more than one image or to
  /// none, and those that the user put on one of these later.
  var annotationsAbove: Set<AnnotationID> {
    var above: Set<AnnotationID> = []
    var areas: [CGRect] = []
    for one in annotations where !one.isCut {
      if case .image(let id) = one.owner {
        // What changes how its image looks has to stay on it.
        if areas.isEmpty || one.annotation.staysInImage { continue }
        let area = onSurface(one).bounds.applying(BoardSurface.toBoard)
        guard areas.contains(where: { $0.intersects(area) }) else { continue }
        // Another image covers it.
        if let top = image(at: area.middle), top.id != id { continue }
        areas.append(area)
      } else {
        areas.append(onSurface(one).bounds.applying(BoardSurface.toBoard))
      }
      above.insert(one.annotation.id)
    }
    return above
  }

  /// The Annotation that the user sees on top at `point` of the surface. An image covers those of
  /// the images behind it.
  func annotation(at point: CGPoint, tolerance: CGFloat) -> AnnotationID? {
    func top(where isMeant: (BoardAnnotation) -> Bool) -> AnnotationID? {
      annotations.last {
        !$0.isCut && isMeant($0) && onSurface($0).contains(point, tolerance: tolerance)
      }?.annotation.id
    }
    let above = annotationsAbove
    if let hit = top(where: { above.contains($0.annotation.id) }) { return hit }
    let place = point.applying(BoardSurface.toBoard)
    for image in images.reversed() {
      if let hit = top(where: { $0.owner == .image(image.id) }) { return hit }
      if image.frame.contains(place) { return nil }
    }
    return nil
  }

  // MARK: What they belong to

  /// Takes over what the tools made of the Annotations on the surface, and decides what each one
  /// belongs to. For those in `new` it decides again, also at the same place: a text grows while the
  /// user writes it.
  ///
  /// Only another place can change the owner. Another colour or other words do not.
  mutating func adopt(_ surface: [any Annotation], new: Set<AnnotationID> = []) {
    let old = Dictionary(
      annotations.map { ($0.annotation.id, $0) }, uniquingKeysWith: { first, _ in first })
    annotations = surface.map { annotation in
      if !new.contains(annotation.id), let before = old[annotation.id] {
        let shown = onSurface(before)
        if shown.isEqual(to: annotation) { return before }
        if shown.isPlaced(as: annotation) { return owned(annotation, by: before.owner) }
      }
      return owned(annotation, by: owner(at: annotation))
    }
  }

  private func owned(
    _ annotation: any Annotation, by owner: BoardAnnotation.Owner
  ) -> BoardAnnotation {
    var annotation = annotation
    switch owner {
    case .image(let id), .over(let id):
      if let way = toSurface(id) { annotation = annotation.placed(by: way.inverted()) }
    case .link(let start, let end):
      annotation.moveEnds([start, end].map { toSurface($0)?.inverted() })
    case .board: break
    }
    return BoardAnnotation(annotation: annotation, owner: owner)
  }

  /// What this Annotation of the surface is about, from where it lies.
  private func owner(at annotation: any Annotation) -> BoardAnnotation.Owner {
    if annotation is any LineShaped {
      // A line is about what it starts from and points at, not about what it crosses.
      let ends = annotation.anchors.map { image(at: $0.applying(BoardSurface.toBoard))?.id }
      if let start = ends.first ?? nil, let end = ends.last ?? nil, start != end {
        return .link(start, end)
      }
      if let one = ends.compactMap(\.self).first { return .image(one) }
    }
    let area = annotation.area.applying(BoardSurface.toBoard)
    // Beside its image, what changes how that looks would not be seen.
    func own(_ image: BoardImage) -> BoardAnnotation.Owner {
      annotation.staysInImage && !image.frame.contains(area) ? .over(image.id) : .image(image.id)
    }
    func cover(_ image: BoardImage) -> CGFloat {
      let common = image.frame.intersection(area)
      // A straight line has no area, but still covers something.
      return common.isNull ? 0 : max(common.width, 0.01) * max(common.height, 0.01)
    }
    let touched = images.filter { cover($0) > 0 }
    // The user sees nothing of the images beneath this one there.
    if let top = touched.last, top.frame.contains(area) { return own(top) }
    if touched.count > 1 {
      // Its middle says best what a word or a number is about.
      if annotation is any ScaledFromCorners, let image = image(at: area.middle) {
        return .over(image.id)
      }
      // From the top, so of two that it covers alike it gets the one the user sees.
      if let most = touched.reversed().max(by: { cover($0) < cover($1) }) {
        return .over(most.id)
      }
    }
    if let image = touched.first { return own(image) }
    let nearest = images.map { (image: $0, gap: $0.frame.gap(to: area)) }
      .min { $0.gap < $1.gap }
    guard let nearest, nearest.gap <= Self.captionDistance else { return .board }
    return own(nearest.image)
  }

  // MARK: With their images

  /// Hides the Annotations that lie only in what the crop of their image took away, and shows those
  /// again that a wider one brings back. A caption beside the image was never part of it, so it
  /// follows the edges it lies beyond.
  mutating func annotationsFollowCrop(
    of image: BoardImage.ID, from old: CGRect, to new: CGRect
  ) {
    let (before, after) = (EditorContent(crop: old), EditorContent(crop: new))
    for index in annotations.indices where annotations[index].owner == .image(image) {
      let one = annotations[index]
      if !one.isCut, let distance = one.annotation.area.followingEdges(from: old, to: new) {
        annotations[index].annotation.move(by: distance)
        continue
      }
      annotations[index].isCut =
        (one.isCut || before.shows(one.annotation)) && !after.shows(one.annotation)
    }
  }

  /// Takes away what belongs to these images. A line goes with either of its images.
  mutating func removeAnnotations(of ids: Set<BoardImage.ID>) {
    annotations.removeAll { !ids.isDisjoint(with: $0.owner.images) }
  }

  /// Gives each copy of an image copies of its Annotations. `copies` has the new ID for each old
  /// one. A line between two images is copied when both are.
  mutating func copyAnnotations(to copies: [BoardImage.ID: BoardImage.ID]) {
    annotations += annotations.compactMap { one in
      var new = one
      switch one.owner {
      case .image(let id):
        guard let copy = copies[id] else { return nil }
        new.owner = .image(copy)
      case .over(let id):
        guard let copy = copies[id] else { return nil }
        new.owner = .over(copy)
      case .link(let start, let end):
        guard let start = copies[start], let end = copies[end] else { return nil }
        new.owner = .link(start, end)
      case .board: return nil
      }
      new.annotation.id = AnnotationID()
      return new
    }
  }
}

extension BoardAnnotation {
  /// This on the surface. `toSurface` is the way there from the pixels of each image.
  func onSurface(_ toSurface: (BoardImage.ID) -> CGAffineTransform?) -> any Annotation {
    switch owner {
    case .board, .link: return asDrawn(toSurface).annotation
    case .image(let id), .over(let id):
      return toSurface(id).map(annotation.placed) ?? annotation
    }
  }

  /// This in the measures it is drawn with, and the way from there to the Board. macOS spaces
  /// letters differently at each size, so a text is always drawn in the measures of its owner.
  func asDrawn(
    _ toSurface: (BoardImage.ID) -> CGAffineTransform?
  ) -> (annotation: any Annotation, toBoard: CGAffineTransform) {
    switch owner {
    case .board: return (annotation, BoardSurface.toBoard)
    case .image(let id), .over(let id):
      return (annotation, (toSurface(id) ?? .identity).concatenating(BoardSurface.toBoard))
    case .link(let start, let end):
      var line = annotation
      line.moveEnds([toSurface(start), toSurface(end)])
      return (line, BoardSurface.toBoard)
    }
  }
}

extension Annotation {
  /// Moves each point that says where a line is by its own way.
  fileprivate mutating func moveEnds(_ ways: [CGAffineTransform?]) {
    anchors = zip(anchors, ways).map { $0.applying($1 ?? .identity) }
  }
}

extension CGRect {
  fileprivate var middle: CGPoint { CGPoint(x: midX, y: midY) }

  /// How far this must move to be as far from the edges of `new` as it was from those of `old`.
  /// `nil` if it was not outside `old`.
  fileprivate func followingEdges(from old: CGRect, to new: CGRect) -> CGVector? {
    func distance(
      _ own: (CGFloat, CGFloat), _ old: (CGFloat, CGFloat), _ new: (CGFloat, CGFloat)
    ) -> (CGFloat, isOutside: Bool) {
      if own.0 >= old.1 { return (new.1 - old.1, true) }
      if own.1 <= old.0 { return (new.0 - old.0, true) }
      // Along an edge it moves only as far as it must, or it would lie beside a shorter one.
      guard own.0 >= old.0, own.1 <= old.1 else { return (0, false) }
      return (max(new.0 - own.0, min(0, new.1 - own.1)).rounded(), false)
    }
    let x = distance((minX, maxX), (old.minX, old.maxX), (new.minX, new.maxX))
    let y = distance((minY, maxY), (old.minY, old.maxY), (new.minY, new.maxY))
    return x.isOutside || y.isOutside ? CGVector(dx: x.0, dy: y.0) : nil
  }

  /// The shortest way between the two.
  fileprivate func gap(to other: CGRect) -> CGFloat {
    hypot(
      max(0, other.minX - maxX, minX - other.maxX), max(0, other.minY - maxY, minY - other.maxY))
  }
}
