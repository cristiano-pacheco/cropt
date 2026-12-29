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
