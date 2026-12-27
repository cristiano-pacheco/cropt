import CoreGraphics

/// Finds how far the content moved between two frames of a Scrolling Capture.
///
/// It would rather find nothing than be wrong: a warning costs the user a moment, and a wrong join
/// spoils the image without anybody noticing. So a movement counts only when
/// - enough rows with detail agree. The larger the movement, the more rows it needs;
/// - what does not agree stays in a few small places, such as a blinking cursor or the row under
///   the pointer. The larger the movement, the less may disagree;
/// - no other movement fits about as well, as happens with repeated content.
struct FrameMatcher: Sendable {
  /// How the content moved between two frames.
  struct Movement: Sendable {
    /// How many pixels the content moved up. It is 0 when nothing moved and negative when the user
    /// scrolled back.
    let distance: Int
    /// The rows of the frame between a fixed header and a fixed footer.
    let scrollingRows: Range<Int>
  }

  /// How many pixels fit in one point, so that limits mean the same on every display.
  let scale: Int

  /// How the content moved from `old` to `new`, or `nil` when there is no reliable answer.
  func movement(from old: ScrollFrame, to new: ScrollFrame) -> Movement? {
    guard old.width == new.width, old.height == new.height else { return nil }

    let whole = Comparison(old: old, new: new, rows: 0..<new.height, scale: scale)
    let still = whole.mismatch(movedBy: 0)
    let unmoved = Movement(distance: 0, scrollingRows: whole.rows)
    if still?.rows == 0 { return unmoved }

    // Rows that stay in place at the top and bottom may be a fixed header and footer. They would
    // contradict every movement.
    let middle = Comparison(old: old, new: new, rows: whole.rowsBetweenFixedEdges(), scale: scale)
    var candidates = middle.likelyMovements().compactMap { movement in
      middle.acceptableMismatch(movedBy: movement).map { (movement: movement, mismatch: $0) }
    }
    if let still = whole.acceptableMismatch(movedBy: 0) {
      candidates.append((movement: 0, mismatch: still))
    }

    if !candidates.isEmpty {
      // A movement without enough proof cannot win, but it can still raise a doubt.
      let winners = candidates.filter { candidate in
        middle.isProven(candidate.mismatch, movedBy: candidate.movement)
          && candidates.allSatisfy {
            $0.movement == candidate.movement
              || $0.mismatch.isClearlyWorse(than: candidate.mismatch, scale: scale)
          }
      }
      guard winners.count == 1, let winner = winners.first else { return nil }
      return Movement(distance: winner.movement, scrollingRows: middle.rows)
    }

    // A cursor that blinks on an otherwise blank page: too little detail to match, but nothing
    // worth a warning either.
    if let still, still.places <= 1, still.rows * 20 <= new.height { return unmoved }
    return nil
  }
}

/// Where two frames disagree once one of them is moved.
private struct Mismatch {
  /// How many rows disagree, with the small gaps between them.
  var rows = 0
  /// How many separate places those rows are in.
  var places = 0
  /// How many rows with detail agree.
  var evidence = 0
  /// How many tiles are not equal, although they may be within the tolerance.
  var inexactTiles = 0
  var comparedTiles = 0

  func isClearlyWorse(than best: Mismatch, scale: Int) -> Bool {
    // The start and the end of what is shown can look the same by chance, such as two empty table
    // rows. That is weak next to a movement that explains nearly everything.
    if best.rows == 0, evidence * 5 < best.evidence * 2 { return true }
    if rows >= 3 * best.rows + 4 * scale { return true }
    // In a soft image, such as a photo of the sky, neighbouring rows are within the tolerance.
    // Only the right movement makes the tiles exactly equal.
    return best.rows == 0
      && inexactTiles * best.comparedTiles
        > (3 * best.inexactTiles + best.comparedTiles / 50) * comparedTiles
  }
}

/// Compares the same range of rows of two frames.
private struct Comparison {
  let old: ScrollFrame
  let new: ScrollFrame
  /// The rows to look at in both frames.
  let rows: Range<Int>
  let scale: Int

  private static let mostPlaces = 3

  // MARK: Fixed edges

  /// Leaves out the rows at the top and bottom that look the same in both frames, up to a third of
  /// the height at each end.
  func rowsBetweenFixedEdges() -> Range<Int> {
    let limit = rows.count / 3
    let top = rows.prefix(limit).prefix(while: isFixed).count
    let bottom = rows.suffix(limit).reversed().prefix(while: isFixed).count
    return (rows.lowerBound + top)..<(rows.upperBound - bottom)
  }

  private func isFixed(_ row: Int) -> Bool {
    let start = row * new.tilesPerRow
    return (start..<(start + new.tilesPerRow)).allSatisfy {
      !new.tiles[$0].differs(
        from: old.tiles[$0], byMoreThan: ScrollFrame.seeThroughTolerance)
    }
  }

  // MARK: Limits

  /// How many rows with detail must agree before a movement is worth considering: one line of text.
  private var leastEvidence: Int { 8 * scale }

  /// Whether enough rows agree to rely on this movement.
  func isProven(_ mismatch: Mismatch, movedBy movement: Int) -> Bool {
    mismatch.evidence >= abs(movement) * 3 / 10
  }

  private func isAcceptable(_ mismatch: Mismatch, movedBy movement: Int) -> Bool {
    let overlap = rows.count - abs(movement)
    guard mismatch.evidence >= leastEvidence, mismatch.evidence * 2 >= mismatch.rows else {
      return false
    }
    let share = Double(mismatch.rows) / Double(overlap)
    switch Double(overlap) / Double(rows.count) {
    case 0.7...:
      // One larger place may be an image that has just loaded. When nothing else moves either, it
      // may just as well be content that jumped between fixed text.
      if movement == 0 { return share <= 0.2 }
      return share <= (mismatch.places <= 1 ? 0.4 : 0.2)
    case 0.5...:
      return share <= 0.15
    default:
      return mismatch.places <= 1 && share <= 0.05
    }
  }

  // MARK: Movements

  /// The movements worth a full comparison, judged by the row summaries.
  func likelyMovements() -> [Int] {
    let farthest = rows.count * 3 / 4
    return (-farthest...farthest).filter {
      $0 != 0 && isPossible(movedBy: $0) && isLikely(movedBy: $0)
    }
  }

  /// The rows of `new` that show something `old` shows too, `movement` rows lower.
  private func sharedRows(movedBy movement: Int) -> Range<Int> {
    max(
      rows.lowerBound, rows.lowerBound - movement)..<min(
        rows.upperBound, rows.upperBound - movement)
  }

  private func hasSameSummary(_ row: Int, movedBy movement: Int) -> Bool {
    let marks = new.summaries[row].bytes(
      differingFrom: old.summaries[row + movement], byMoreThan: 3)
    return marks.sumOfBytes <= new.scrollBarParts
  }

  /// Rejects most movements after a look at every eighth row.
  private func isPossible(movedBy movement: Int) -> Bool {
    let sample = stride(from: 0, to: rows.count - abs(movement), by: 8)
    let limit = (rows.count - abs(movement)) / 8 * 3 / 4
    let first = sharedRows(movedBy: movement).lowerBound
    var different = 0
    for offset in sample where !hasSameSummary(first + offset, movedBy: movement) {
      different += 1
      if different > limit { return false }
    }
    return true
  }

  /// Looks at every row, with limits more lenient than those of the full comparison.
  private func isLikely(movedBy movement: Int) -> Bool {
    let shared = sharedRows(movedBy: movement)
    let limit = shared.count * 11 / 20
    var different = 0
    var evidence = 0
    for row in shared {
      if !hasSameSummary(row, movedBy: movement) {
        different += 1
        if different > limit { return false }
      } else if new.hasDetail[row] {
        evidence += 1
      }
    }
    return evidence >= leastEvidence && evidence * 2 >= different
  }

  /// Compares every pixel. Returns `nil` when too much is different.
  func acceptableMismatch(movedBy movement: Int) -> Mismatch? {
    guard let mismatch = mismatch(movedBy: movement),
      isAcceptable(mismatch, movedBy: movement)
    else { return nil }
    return mismatch
  }

  /// Compares every pixel. Stops and returns `nil` once no limit could allow the difference.
  func mismatch(movedBy movement: Int) -> Mismatch? {
    let shared = sharedRows(movedBy: movement)
    var places = MismatchPlaces(
      gap: 8 * scale, widestStrip: new.scrollBarTiles, longStrip: 24 * scale)
    for row in shared {
      let difference = rowDifference(row, movedBy: movement)
      places.add(row: row, differentTiles: difference.tiles, hasDetail: new.hasDetail[row])
      places.mismatch.inexactTiles += difference.inexact
      if places.mismatch.places > Self.mostPlaces
        || places.mismatch.rows > shared.count * 2 / 5
      {
        return nil
      }
    }
    places.endStrip()
    places.mismatch.comparedTiles = shared.count * new.tilesPerRow
    return places.mismatch
  }

  private func rowDifference(
    _ row: Int, movedBy movement: Int
  ) -> (tiles: ClosedRange<Int>?, inexact: Int) {
    let newStart = row * new.tilesPerRow
    let oldStart = (row + movement) * old.tilesPerRow
    // Most rows of the right movement are equal, and this finds out faster.
    var changedBits = ScrollFrame.Tile.zero
    for tile in 0..<new.tilesPerRow {
      changedBits |= new.tiles[newStart + tile] ^ old.tiles[oldStart + tile]
    }
    guard changedBits.sumOfBytes != 0 else { return (nil, 0) }

    var tiles: ClosedRange<Int>?
    var inexact = 0
    for tile in 0..<new.tilesPerRow {
      let first = new.tiles[newStart + tile]
      let second = old.tiles[oldStart + tile]
      // One step of difference is only rounding.
      guard first.differs(from: second, byMoreThan: 1) else { continue }
      inexact += 1
      if first.differs(from: second, byMoreThan: ScrollFrame.tolerance) {
        tiles = (tiles?.lowerBound ?? tile)...tile
      }
    }
    return (tiles, inexact)
  }
}

/// Gathers the rows that disagree into places, from top to bottom.
///
/// A long narrow strip does not count. It is a scroll bar, which moves by itself.
private struct MismatchPlaces {
  /// Places closer than this are one place.
  let gap: Int
  /// The most tiles side by side that can be a scroll bar.
  let widestStrip: Int
  /// The shortest strip that can be a scroll bar. Letters and digits are shorter.
  let longStrip: Int
  var mismatch = Mismatch()

  private var lastRow: Int?
  private var strip: (rows: ClosedRange<Int>, tiles: ClosedRange<Int>)?

  init(gap: Int, widestStrip: Int, longStrip: Int) {
    self.gap = gap
    self.widestStrip = widestStrip
    self.longStrip = longStrip
  }

  mutating func add(row: Int, differentTiles: ClosedRange<Int>?, hasDetail: Bool) {
    guard let tiles = differentTiles else {
      endStrip()
      if hasDetail { mismatch.evidence += 1 }
      return
    }
    if let current = strip {
      let left = min(current.tiles.lowerBound, tiles.lowerBound)
      let right = max(current.tiles.upperBound, tiles.upperBound)
      if right - left < widestStrip {
        strip = (current.rows.lowerBound...row, left...right)
        return
      }
      endStrip()
    }
    if tiles.count <= widestStrip {
      strip = (row...row, tiles)
    } else {
      count(row...row)
    }
  }

  /// Counts the strip that just ended, unless it is long enough to be a scroll bar.
  mutating func endStrip() {
    guard let strip else { return }
    self.strip = nil
    if strip.rows.count < longStrip { count(strip.rows) }
  }

  private mutating func count(_ rows: ClosedRange<Int>) {
    if let lastRow, rows.lowerBound - lastRow <= gap {
      mismatch.rows += rows.upperBound - lastRow
    } else {
      mismatch.rows += rows.count
      mismatch.places += 1
    }
    lastRow = rows.upperBound
  }
}
