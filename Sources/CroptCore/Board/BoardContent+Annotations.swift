import CoreGraphics

/// Annotations and their owners.
extension BoardContent {
  /// How far a caption may be from an image to belong to it, in points of the Board.
  private static let captionDistance: CGFloat = 60

  // MARK: Where they are

  /// All Annotations on the surface, for the tools.
  var annotationsOnSurface: [any Annotation] { annotations.map(onSurface) }

  func onSurface(_ one: BoardAnnotation) -> any Annotation {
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
  /// What hides a part of the image is always among them, also when it reaches beyond the image.
  func annotations(
    of image: BoardImage.ID, without above: Set<AnnotationID>
  ) -> [any Annotation] {
    annotations.filter {
      if $0.annotation.hidesBeneath { return $0.owner == .image(image) || $0.owner == .over(image) }
      return $0.owner == .image(image) && !$0.isCut && !above.contains($0.annotation.id)
    }
    .map(\.annotation.onWholePixels)
  }

  /// All Annotations in the measures of this image, also those that its crop took away.
  func allAnnotations(of image: BoardImage.ID) -> [any Annotation] {
    annotations.filter { $0.owner == .image(image) || $0.owner == .over(image) }
      .map(\.annotation.onWholePixels)
  }

  /// One numbering for the whole Board. As in the Editor, a crop does not change it.
  var counterNumbers: [AnnotationID: Int] {
    let counters = annotations.map(\.annotation).filter { $0 is CounterAnnotation }
    return Dictionary(zip(counters.map(\.id), 1...), uniquingKeysWith: { first, _ in first })
  }

  /// What the Annotations cover, in points of the Board. Null when there is none.
  var annotationBounds: CGRect {
    annotations.filter { !$0.isCut && !$0.isClipped }.reduce(CGRect.null) {
      $0.union(onSurface($1).area.applying(BoardSurface.toBoard))
    }
  }

  /// The Annotations that lie above all images: those that belong to more than one image or to
  /// none, and those that the user put on one of these later. Also what an image shows beyond its
  /// edge, when the image behind it hides that.
  var annotationsAbove: Set<AnnotationID> {
    var above: Set<AnnotationID> = []
    var areas: [CGRect] = []
    var hidden: [CGRect] = []
    for (index, one) in annotations.enumerated() where !one.isCut {
      if case .image(let id) = one.owner {
        // What hides the image, or darkens all of it, has to stay on it. Another colour can lie on
        // what hides something above the images.
        if one.annotation is SpotlightAnnotation { continue }
        if one.annotation.hidesBeneath {
          guard one.annotation is FilledRectangleAnnotation, !hidden.isEmpty else { continue }
        }
        let isHidden = isHiddenBesideImage(index)
        let area = onSurface(one).bounds.applying(BoardSurface.toBoard)
        let beneath = one.annotation.hidesBeneath ? hidden : areas
        guard isHidden || beneath.contains(where: { $0.intersects(area) }) else { continue }
        // Another image covers it.
        if !isHidden, let top = image(at: area.middle), top.id != id { continue }
        areas.append(area)
      } else {
        areas.append(onSurface(one).bounds.applying(BoardSurface.toBoard))
      }
      if one.annotation.hidesBeneath, let area = areas.last { hidden.append(area) }
      above.insert(one.annotation.id)
    }
    return above
  }

  /// Whether the Annotation at `index` reaches beyond its image, to where an image behind that one
  /// hides it. Drawn with its own image, it would lie on what hides it.
  private func isHiddenBesideImage(_ index: Int) -> Bool {
    guard case .image(let id) = annotations[index].owner,
      let height = images.firstIndex(where: { $0.id == id })
    else { return false }
    let area = onSurface(annotations[index]).bounds.applying(BoardSurface.toBoard)
    guard !images[height].frame.contains(area) else { return false }
    let behind = Set(images[..<height].map(\.id))
    return coverings(over: index).contains {
      behind.contains($0.image) && self.area(of: $0).intersects(area)
    }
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
    let place = point.applying(BoardSurface.toBoard)
    // What hides it there is on an image, and is meant instead.
    let hidden = Set(
      annotations.indices.filter {
        above.contains(annotations[$0].annotation.id)
          && coverings(over: $0).contains { area(of: $0).contains(place) }
      }.map { annotations[$0].annotation.id })
    if let hit = top(where: {
      above.contains($0.annotation.id) && !hidden.contains($0.annotation.id)
    }) {
      return hit
    }
    for image in images.reversed() {
      let isInside = image.frame.contains(place)
      if let hit = top(where: {
        $0.owner == .image(image.id) && (isInside || !$0.isClipped)
          && !hidden.contains($0.annotation.id)
      }) {
        return hit
      }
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
  ///
  /// What works on an image only does nothing beside all of them. It goes back to where it was in
  /// `before`, or away when it is new.
  mutating func adopt(
    _ surface: [any Annotation], new: Set<AnnotationID> = [], before: [BoardAnnotation]? = nil
  ) {
    let old = Dictionary(
      annotations.map { ($0.annotation.id, $0) }, uniquingKeysWith: { first, _ in first })
    let parts = Dictionary(grouping: annotations.filter { $0.partOf != nil }) { $0.partOf }
    let start = before ?? annotations
    let origins = Dictionary(
      start.map { ($0.annotation.id, $0) }, uniquingKeysWith: { first, _ in first })
    // Parts that a mark already has go with it, so moving it back and forth makes no more of them.
    var companions: [AnnotationID: [BoardAnnotation]] = [:]
    for annotation in surface where annotation.hidesBeneath {
      if let one = origins[annotation.id], !onSurface(one).isPlaced(as: annotation) {
        companions[annotation.id] = self.companions(of: one, in: start)
      }
    }
    let replaced = Set(companions.values.joined().map(\.annotation.id))
    annotations = surface.flatMap { annotation -> [BoardAnnotation] in
      if replaced.contains(annotation.id) { return [] }
      // Back where it was, it belongs to what it belonged to.
      if let one = origins[annotation.id], onSurface(one).isEqual(to: annotation) { return [one] }
      let present = parts[annotation.id] ?? []
      if present.isEmpty, !new.contains(annotation.id), let one = old[annotation.id] {
        let shown = onSurface(one)
        if shown.isEqual(to: annotation) { return [one] }
        if shown.isPlaced(as: annotation) { return [owned(annotation, by: one.owner)] }
      }
      guard annotation.hidesBeneath || annotation is SpotlightAnnotation else {
        return [owned(annotation, by: owner(at: annotation))]
      }
      let known = companions[annotation.id] ?? []
      var new = lit(by: annotation)
      if annotation.hidesBeneath {
        if let one = origins[annotation.id] {
          new = self.parts(ofMoving: annotation, from: one, with: known)
        } else {
          new = self.parts(ofHiding: annotation)
          if new.isEmpty, annotation is FilledRectangleAnnotation {
            new = [(annotation, ownerBesideImages(of: annotation))]
          }
        }
      }
      if new.isEmpty {
        // All of it, when another image got a part meanwhile.
        return start.filter { $0.annotation.id == annotation.id } + known
      }
      let all = new.enumerated().map { index, part in
        var one = owned(part.annotation, by: part.owner)
        guard index > 0 else { return one }
        one.isCut = isCutAway(one)
        // The same one as before while the user still draws.
        one.annotation.id =
          index <= present.count
          ? present[index - 1].annotation.id : AnnotationID()
        one.partOf = annotation.id
        return one
      }
      // One that was there before stays whole, so it lies on its parts: a click means all of it.
      return origins[annotation.id] == nil ? all : Array(all.dropFirst() + all.prefix(1))
    }
  }

  /// Makes each part an Annotation like all others, once the user is done.
  mutating func finishParts() {
    for index in annotations.indices { annotations[index].partOf = nil }
  }

  /// A Spotlight darkens the image that its middle lies on, and no other.
  private func lit(
    by annotation: any Annotation
  ) -> [(annotation: any Annotation, owner: BoardAnnotation.Owner)] {
    let area = annotation.area.applying(BoardSurface.toBoard)
    let image =
      image(at: area.middle)
      ?? images.last {
        let common = $0.frame.intersection(area)
        return common.width > 0 && common.height > 0
      }
    return image.map { [(annotation, .image($0.id))] } ?? []
  }

  /// What a Filled Rectangle that touches no image follows: the image of what it hides, or else the
  /// nearest one, as a caption does.
  func ownerBesideImages(of annotation: any Annotation) -> BoardAnnotation.Owner {
    let hidden = annotations.last {
      $0.annotation.id != annotation.id && !$0.isCut && !$0.owner.images.isEmpty
        && !$0.annotation.staysInImage && onSurface($0).area.intersects(annotation.area)
    }
    if let image = hidden?.owner.images.first { return .over(image) }
    let owner = owner(at: annotation)
    return owner.images.first.map { .over($0) } ?? .board
  }

  func owned(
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
    let nearest = images.map { (image: $0, gap: $0.frame.distance(to: area)) }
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
    let start = annotations
    for index in annotations.indices {
      let one = annotations[index]
      let isHiding = one.owner == .over(image) && one.annotation.hidesBeneath
      guard one.owner == .image(image) || isHiding else { continue }
      if !one.isCut, let distance = one.annotation.area.followingEdges(from: old, to: new) {
        annotations[index].annotation.move(by: distance)
        continue
      }
      annotations[index].isCut =
        (one.isCut || before.shows(one.annotation)) && !after.shows(one.annotation)
    }
    keepHiddenBeside(image, croppedFrom: old, since: start)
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
}
