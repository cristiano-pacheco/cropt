import CoreGraphics

/// Redactions and Filled Rectangles on the Board. What they hide has to stay hidden, whatever
/// happens to the images. docs/redaction.md says how.
extension BoardContent {
  /// An area of an image that a Redaction or a Filled Rectangle hides, in pixels of that image.
  struct Covering: Equatable, Sendable {
    let image: BoardImage.ID
    let area: CGRect
  }

  /// How far two parts lie over each other, in points of the Board, so nothing shows between them.
  private static let overlap: CGFloat = 1
  /// Less than this is a rounding error.
  private static let nothing: CGFloat = 0.01

  /// Divides `annotation`, which hides something and is on the surface, between the images it
  /// touches, also those that lie beneath others there. Each part follows its own image, so moving
  /// one uncovers nothing. The first part is the one over the most of an image. Empty when it
  /// touches none.
  ///
  /// The parts of a Filled Rectangle also cover the space beside the images.
  func parts(
    ofHiding annotation: any Annotation
  ) -> [(annotation: any Annotation, owner: BoardAnnotation.Owner)] {
    let box = annotation.area.applying(BoardSurface.toBoard)
    var parts = images.map { (image: $0, area: $0.frame.intersection(box)) }
      .filter { $0.area.width > 0 && $0.area.height > 0 }
    parts.reverse()
    parts.sort { $0.area.width * $0.area.height > $1.area.width * $1.area.height }
    guard annotation is FilledRectangleAnnotation else {
      // Alone, it keeps what lies beyond the edge, so nothing is lost when the user moves it back.
      if parts.count == 1 { return [(annotation, .image(parts[0].image.id))] }
      return parts.map { (annotation.covering($0.area), .image($0.image.id)) }
    }
    guard !parts.isEmpty else { return [] }
    for index in parts.indices {
      let others = parts.indices.filter { $0 != index }.map { parts[$0].area }
      parts[index].area.grow(within: box, upTo: others, overlap: Self.overlap)
    }
    var rest = [box]
    for part in parts { rest = rest.flatMap { $0.subtracting(part.area) } }
    for piece in rest where piece.width > Self.nothing && piece.height > Self.nothing {
      let nearest = parts.min {
        $0.image.frame.distance(to: piece) < $1.image.frame.distance(to: piece)
      }
      guard let nearest else { continue }
      let area = piece.insetBy(dx: -Self.overlap, dy: -Self.overlap).intersection(box)
      parts.append((nearest.image, area))
    }
    return parts.map { part in
      let isInside = part.image.frame.insetBy(dx: -Self.nothing, dy: -Self.nothing)
        .contains(part.area)
      return (
        part.area == box ? annotation : annotation.covering(part.area),
        isInside ? .image(part.image.id) : .over(part.image.id)
      )
    }
  }

  // MARK: Moved and resized

  /// The same for a mark that was there before as `origin`, with the parts `known`, and that the
  /// user moved or resized. It stays whole, with what a crop took away and what lies beyond the
  /// edge, so the way back hides everything again. Its image stays its own while it shows there.
  /// Each other image gets a part. So does one where the mark now covers only what a crop took
  /// away, since that may come back. A Filled Rectangle also leaves with each of these images what it
  /// hides beside that one, such as a caption.
  ///
  /// Empty for a Redaction that shows on no image.
  func parts(
    ofMoving annotation: any Annotation, from origin: BoardAnnotation, with known: [BoardAnnotation]
  ) -> [(annotation: any Annotation, owner: BoardAnnotation.Owner)] {
    let box = annotation.area.applying(BoardSurface.toBoard)
    func size(_ image: BoardImage) -> CGFloat {
      let common = image.frame.intersection(box)
      return common.isNull ? 0 : common.width * common.height
    }
    let shown = images.reversed().filter { size($0) > 0 }
    let main =
      shown.first { origin.owner.images.contains($0.id) } ?? shown.max { size($0) < size($1) }
    let owner: BoardAnnotation.Owner
    if let main {
      let isInside = main.frame.insetBy(dx: -Self.nothing, dy: -Self.nothing).contains(box)
      let isOver = annotation is FilledRectangleAnnotation && !isInside
      owner = isOver ? .over(main.id) : .image(main.id)
    } else {
      guard annotation is FilledRectangleAnnotation else { return [] }
      owner = ownerBesideImages(of: annotation)
    }
    let covered = Set(([origin] + known).flatMap(\.owner.images) + shown.map(\.id))
    let beside = partsBesideImages(of: annotation, without: main?.id)
    return [(annotation, owner)]
      + images.filter { $0.id != main?.id && covered.contains($0.id) }.compactMap { image in
        let area = image.wholeFrame.intersection(box)
        guard area.width > 0, area.height > 0 else { return nil }
        // One part is enough when it hides both.
        let isHidden = beside.contains {
          $0.owner == .over(image.id)
            && $0.annotation.area.applying(BoardSurface.toBoard)
              .insetBy(dx: -Self.nothing, dy: -Self.nothing).contains(area)
        }
        return isHidden ? nil : (annotation.covering(area), .image(image.id))
      }
      + beside
  }

  /// The parts of a Filled Rectangle that reach beyond their image, without those of `main`.
  private func partsBesideImages(
    of annotation: any Annotation, without main: BoardImage.ID?
  ) -> [(annotation: any Annotation, owner: BoardAnnotation.Owner)] {
    guard annotation is FilledRectangleAnnotation else { return [] }
    return parts(ofHiding: annotation).filter { part in
      guard case .over(let id) = part.owner else { return false }
      return id != main
    }
  }

  /// The parts on other images that `parts(ofMoving:from:with:)` made of `one`, and that still lie
  /// beneath it. One whose image moved since then is a mark of its own.
  func companions(of one: BoardAnnotation, in all: [BoardAnnotation]) -> [BoardAnnotation] {
    let whole = onSurface(one)
    let box = whole.area.applying(BoardSurface.toBoard)
    let beside = partsBesideImages(of: whole, without: one.owner.images.first)
    return all.filter { other in
      guard other.annotation.id != one.annotation.id else { return false }
      let part = onSurface(other)
      func isPart(_ expected: any Annotation) -> Bool {
        guard expected.isPlaced(as: part) else { return false }
        var expected = expected
        expected.id = part.id
        expected.anchors = part.anchors
        return expected.isEqual(to: part)
      }
      if case .over = other.owner {
        return beside.contains { $0.owner == other.owner && isPart($0.annotation) }
      }
      guard case .image(let id) = other.owner, !one.owner.images.contains(id) || other.isCut,
        let image = images.first(where: { $0.id == id })
      else { return false }
      let area = image.wholeFrame.intersection(box)
      return area.width > 0 && area.height > 0 && isPart(whole.covering(area))
    }
  }

  /// Whether the crop of its image took all of `one` away.
  func isCutAway(_ one: BoardAnnotation) -> Bool {
    guard case .image(let id) = one.owner, let image = images.first(where: { $0.id == id })
    else { return false }
    return !image.image.content.shows(one.annotation)
  }

  // MARK: Beside a crop

  /// Called after a crop, with the Annotations as they were `since`. A Filled Rectangle above the
  /// images stays on the pixels it hides, or goes with them. What it hid beside the image may have
  /// stayed there, or followed the edge. So a copy goes on hiding that.
  mutating func keepHiddenBeside(
    _ id: BoardImage.ID, croppedFrom old: CGRect, since start: [BoardAnnotation]
  ) {
    guard let image = images.first(where: { $0.id == id }) else { return }
    let oldFrame = image.frame(of: old)
    func area(_ one: BoardAnnotation) -> CGRect {
      onSurface(one).area.applying(BoardSurface.toBoard)
    }
    var added: [(index: Int, copy: BoardAnnotation)] = []
    for (index, mark) in start.enumerated()
    where mark.owner == .over(id) && mark.annotation.hidesBeneath && !mark.isCut {
      let box = area(mark)
      for beneath in 0..<index {
        let (was, now) = (start[beneath], annotations[beneath])
        guard !was.annotation.staysInImage, !was.isCut, !now.isCut else { continue }
        let (from, to) = (area(was), area(now))
        let common = onSurface(was).bounds.applying(BoardSurface.toBoard).intersection(box)
        guard common.width > 0, common.height > 0 else { continue }
        let way = CGVector(dx: to.minX - from.minX, dy: to.minY - from.minY)
        let hidden = common.offsetBy(dx: way.dx, dy: way.dy)
          .insetBy(dx: Self.nothing, dy: Self.nothing)
        let others = annotations[(beneath + 1)...] + added.map(\.copy)
        let isHidden = others.contains {
          $0.annotation.hidesBeneath && !$0.isCut && !$0.isClipped && area($0).contains(hidden)
        }
        guard !isHidden else { continue }
        let isOwn = was.owner == .image(id)
        let pieces = isOwn ? box.subtracting(oldFrame).filter { $0.intersects(common) } : [box]
        let other = was.owner.images.first { $0 != id }
        let owner = isOwn ? .over(id) : other.map { BoardAnnotation.Owner.over($0) } ?? .board
        for piece in pieces {
          var copy = onSurface(mark).covering(piece.offsetBy(dx: way.dx, dy: way.dy))
          copy.id = AnnotationID()
          added.append((index, owned(copy, by: owner)))
        }
      }
    }
    for one in added.reversed() { annotations.insert(one.copy, at: one.index + 1) }
  }

  // MARK: Above the images

  /// What the Annotation at `index` lies beneath on the images. One above all images would
  /// otherwise show over a Redaction that the user drew on it.
  func coverings(over index: Int) -> [Covering] {
    // It hides something itself, and an area left free would show that.
    guard !annotations[index].annotation.hidesBeneath else { return [] }
    return annotations[(index + 1)...].compactMap { one in
      guard one.annotation.hidesBeneath, case .image(let id) = one.owner,
        let image = images.first(where: { $0.id == id })
      else { return nil }
      let area = one.annotation.onWholePixels.area.intersection(image.image.content.crop)
      return area.isEmpty ? nil : Covering(image: id, area: area)
    }
  }

  /// Where `covering` is on the Board.
  func area(of covering: Covering) -> CGRect {
    images.first { $0.id == covering.image }?.frame(of: covering.area) ?? .null
  }
}

extension Annotation {
  /// The same over whole pixels of its image when it hides something. A pixel that it covered only
  /// in part would show a trace.
  var onWholePixels: any Annotation {
    guard hidesBeneath, var new = self as? any BoxShaped else { return self }
    new.box = new.box.onWholePixels
    return new
  }

  /// The same over `area` of the Board. It is on the surface.
  fileprivate func covering(_ area: CGRect) -> any Annotation {
    guard var new = self as? any BoxShaped else { return self }
    new.box = area.applying(BoardSurface.fromBoard)
    return new
  }
}

extension CGRect {
  /// All whole pixels that this touches. One that it reaches only by a rounding error is none.
  var onWholePixels: CGRect {
    let error = 0.0001
    guard !isNull, !isInfinite else { return self }
    let (left, top) = ((minX + error).rounded(.down), (minY + error).rounded(.down))
    return CGRect(
      x: left, y: top, width: max(0, (maxX - error).rounded(.up) - left),
      height: max(0, (maxY - error).rounded(.up) - top))
  }

  /// Makes this larger in each direction, as far as `box` or the next of `others`.
  fileprivate mutating func grow(within box: CGRect, upTo others: [CGRect], overlap: CGFloat) {
    let error = 0.01
    var (left, top, right, bottom) = (minX, minY, maxX, maxY)
    func isBeside(_ low: CGFloat, _ high: CGFloat, _ otherLow: CGFloat, _ otherHigh: CGFloat)
      -> Bool
    { min(high, otherHigh) - max(low, otherLow) > overlap + error }

    let inRow = others.filter { isBeside(top, bottom, $0.minY, $0.maxY) }
    let nextRight = inRow.map(\.minX).filter { $0 >= right - error }.min() ?? .infinity
    let nextLeft = inRow.map(\.maxX).filter { $0 <= left + error }.max() ?? -.infinity
    if nextRight > right + error { right = min(box.maxX, nextRight + overlap) }
    if nextLeft < left - error { left = max(box.minX, nextLeft - overlap) }
    let inColumn = others.filter { isBeside(left, right, $0.minX, $0.maxX) }
    let nextBelow = inColumn.map(\.minY).filter { $0 >= bottom - error }.min() ?? .infinity
    let nextAbove = inColumn.map(\.maxY).filter { $0 <= top + error }.max() ?? -.infinity
    if nextBelow > bottom + error { bottom = min(box.maxY, nextBelow + overlap) }
    if nextAbove < top - error { top = max(box.minY, nextAbove - overlap) }
    self = CGRect(x: left, y: top, width: right - left, height: bottom - top)
  }

  /// What is left of this without `other`, in at most four parts.
  fileprivate func subtracting(_ other: CGRect) -> [CGRect] {
    let common = intersection(other)
    guard !common.isNull, common.width > 0, common.height > 0 else { return [self] }
    return [
      CGRect(x: minX, y: minY, width: width, height: common.minY - minY),
      CGRect(x: minX, y: common.maxY, width: width, height: maxY - common.maxY),
      CGRect(x: minX, y: common.minY, width: common.minX - minX, height: common.height),
      CGRect(x: common.maxX, y: common.minY, width: maxX - common.maxX, height: common.height),
    ].filter { $0.width > 0 && $0.height > 0 }
  }

  /// The shortest way between the two.
  func distance(to other: CGRect) -> CGFloat {
    hypot(
      max(0, other.minX - maxX, minX - other.maxX), max(0, other.minY - maxY, minY - other.maxY))
  }
}
