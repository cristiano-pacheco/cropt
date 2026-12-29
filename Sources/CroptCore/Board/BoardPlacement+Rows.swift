import CoreGraphics

/// The tidy layouts: images in rows, where the user only chooses the order.
extension BoardPlacement {
  /// What the rows look like now. After the user moved an image to another row, that may no longer
  /// be what was chosen.
  static func shownLayout(of content: BoardContent) -> BoardLayout {
    let rows = content.rows
    let fits =
      switch content.layout {
      case .row: rows.count <= 1
      case .column: rows.allSatisfy { $0.count <= 1 }
      case .twoRows: rows.count <= 2
      case .grid, .free: true
      }
    return fits ? content.layout : rows.count == 2 ? .twoRows : .grid
  }

  /// Goes on where the rows end.
  static func append(_ ids: [BoardImage.ID], to rows: inout BoardRows, in layout: BoardLayout) {
    switch layout {
    case .row:
      if rows.isEmpty { rows.append([]) }
      rows[rows.count - 1] += ids
    case .column:
      rows += ids.map { [$0] }
    case .twoRows:
      let all = rows.flatMap { $0 } + ids
      let half = (all.count + 1) / 2
      rows = [Array(all.prefix(half)), Array(all.dropFirst(half))]
    case .grid, .free:
      // Up to three look best side by side.
      let count = rows.joined().count + ids.count
      let wanted = count <= 3 ? count : Int(Double(count).squareRoot().rounded(.up))
      let length = max(wanted, rows.map(\.count).max() ?? 0)
      for id in ids {
        if let last = rows.last, last.count < length {
          rows[rows.count - 1].append(id)
        } else {
          rows.append([id])
        }
      }
    }
    rows.removeAll(where: \.isEmpty)
  }

  /// Puts `new` right after `id`.
  static func insert(_ new: BoardImage.ID, after id: BoardImage.ID, in rows: inout BoardRows) {
    for row in rows.indices {
      guard let place = rows[row].firstIndex(of: id) else { continue }
      return rows[row].insert(new, at: place + 1)
    }
  }

  static func without(_ ids: Set<BoardImage.ID>, in rows: BoardRows) -> BoardRows {
    rows.map { $0.filter { !ids.contains($0) } }.filter { !$0.isEmpty }
  }

  // MARK: Sizes and places

  /// Puts every image in its place in the rows. In a row all have the same height, and rows of
  /// nearly the same width get the same width, so all edges line up. None is ever enlarged, and a
  /// size that the user chose stays.
  ///
  /// With `keepsSizes` they only move. While the user drags, rows that also change their scale would
  /// run away from the pointer.
  static func layOut(_ content: inout BoardContent, keepsSizes: Bool = false) {
    guard content.layout.isTidy else { return }
    let indices = Dictionary(
      uniqueKeysWithValues: content.images.indices.map { (content.images[$0].id, $0) })
    let rows = content.rows.map { row in row.compactMap { indices[$0] } }
    if !keepsSizes { setSizes(of: &content.images, in: rows) }

    var y: CGFloat = 0
    for row in rows {
      var x: CGFloat = 0
      for index in row {
        content.images[index].frame.origin = CGPoint(x: x, y: y)
        x += content.images[index].frame.width + gap
      }
      y += (row.map { content.images[$0].frame.height }.max() ?? 0) + gap
    }
  }

  private static func setSizes(of images: inout [BoardImage], in rows: [[Int]]) {
    for row in rows.map({ $0.filter { !images[$0].isSized } }) {
      let heights = row.map { images[$0].naturalSize.height }.sorted()
      guard !heights.isEmpty else { continue }
      // The lowest one decides, unless it is so small that it would make the others tiny. That one
      // keeps its size.
      let middle = heights[heights.count / 2]
      let common = heights.first { $0 >= middle * 0.6 } ?? middle
      for index in row {
        let natural = images[index].naturalSize
        let scale = min(1, common / natural.height)
        images[index].frame.size = CGSize(
          width: natural.width * scale, height: natural.height * scale)
      }
    }
    justify(rows, of: &images)
  }

  /// Makes rows of nearly the same width as wide as the narrowest of them. A row that is much
  /// shorter, such as the last one, stays short. A row with a size that the user chose stays too, and
  /// does not count for the others.
  private static func justify(_ rows: [[Int]], of images: inout [BoardImage]) {
    func gaps(_ row: [Int]) -> CGFloat { CGFloat(row.count - 1) * gap }
    let rows = rows.filter { !$0.contains { images[$0].isSized } }
    let widths = rows.map { row in row.reduce(gaps(row)) { $0 + images[$1].frame.width } }
    guard let widest = widths.max(), let target = widths.filter({ $0 >= widest * 0.7 }).min()
    else { return }
    for (row, width) in zip(rows, widths) where width > target {
      let scale = (target - gaps(row)) / (width - gaps(row))
      guard scale > 0 else { continue }
      for index in row {
        images[index].frame.size.width *= scale
        images[index].frame.size.height *= scale
      }
    }
  }

  // MARK: Moving

  /// Moves images to where the pointer is: into a row, or between two as a row of their own. The
  /// others make room. Returns whether something changed.
  ///
  /// It looks at the rows as they are now, with the images already in their new place. So the answer
  /// stays the same while the pointer rests, and the others never jump to and fro. `slop` makes the
  /// space between rows easier to hit.
  static func move(
    _ ids: Set<BoardImage.ID>, to point: CGPoint, slop: CGFloat, in content: inout BoardContent
  ) -> Bool {
    // Only to a place that holds. When making room would take that place from under the pointer
    // again, the images stay until the pointer goes further.
    var next = content
    var seen = [content.rows]
    while let rows = rows(of: next, moving: ids, to: point, slop: slop) {
      if seen.contains(rows) { return false }
      seen.append(rows)
      next.rows = rows
      layOut(&next, keepsSizes: true)
    }
    guard next.rows != content.rows else { return false }
    content = next
    return true
  }

  /// The rows with `ids` at `point`, or `nil` when they are there already.
  private static func rows(
    of content: BoardContent, moving ids: Set<BoardImage.ID>, to point: CGPoint, slop: CGFloat
  ) -> BoardRows? {
    let rows = content.rows
    let frames = Dictionary(uniqueKeysWithValues: content.images.map { ($0.id, $0.frame) })
    let moved = rows.flatMap { $0 }.filter(ids.contains)
    let bands = rows.map { row in
      row.compactMap { frames[$0] }.reduce(CGRect.null) { $0.union($1) }
    }
    guard let first = bands.first, let last = bands.last else { return nil }
    func isAlone(_ row: Int) -> Bool { rows[row].allSatisfy(ids.contains) }

    var newRow: Int?
    if point.y < first.minY - slop {
      newRow = 0
    } else if point.y > last.maxY + slop {
      newRow = rows.count
    } else {
      for index in rows.indices.dropLast() where !isAlone(index) && !isAlone(index + 1) {
        let middle = (bands[index].maxY + bands[index + 1].minY) / 2
        if abs(point.y - middle) <= max(gap / 2, slop) { newRow = index + 1 }
      }
    }
    var result = rows.map { $0.filter { !ids.contains($0) } }
    if let newRow {
      result.insert(moved, at: newRow)
    } else {
      let row = bands.indices.last { bands[$0].minY - gap / 2 <= point.y } ?? 0
      let place = result[row].filter { (frames[$0]?.midX ?? 0) < point.x }.count
      result[row].insert(contentsOf: moved, at: place)
    }
    result.removeAll(where: \.isEmpty)
    return result == rows ? nil : result
  }

  /// Moves images one place to the side, or to the row above or below. Several move together. In a
  /// column every key goes one place up or down, so it stays a column.
  static func step(
    _ ids: Set<BoardImage.ID>, by distance: CGVector, in content: inout BoardContent
  ) {
    let rows = content.rows
    guard let row = rows.firstIndex(where: { $0.contains(where: ids.contains) }),
      let place = rows[row].firstIndex(where: ids.contains)
    else { return }
    let moved = rows.flatMap { $0 }.filter(ids.contains)
    var rest = rows.map { $0.filter { !ids.contains($0) } }
    if rows.allSatisfy({ $0.count == 1 }), rows.count > 1 {
      var column = rest.flatMap { $0 }
      let next = row + (distance.dx + distance.dy > 0 ? 1 : -1)
      guard (0...column.count).contains(next) else { return }
      column.insert(contentsOf: moved, at: next)
      rest = column.map { [$0] }
    } else if distance.dy != 0 {
      let other = row + (distance.dy > 0 ? 1 : -1)
      guard rest.indices.contains(other) else { return }
      let middles = Dictionary(uniqueKeysWithValues: content.images.map { ($0.id, $0.frame.midX) })
      let middle = middles[rows[row][place]] ?? 0
      rest[other].insert(
        contentsOf: moved, at: rest[other].filter { (middles[$0] ?? 0) < middle }.count)
    } else {
      let next = place + (distance.dx > 0 ? 1 : -1)
      if (0...rest[row].count).contains(next) {
        rest[row].insert(contentsOf: moved, at: next)
      } else {
        // On from the end of a row to the start of the next one.
        let other = row + (distance.dx > 0 ? 1 : -1)
        guard rest.indices.contains(other) else { return }
        rest[other].insert(contentsOf: moved, at: distance.dx > 0 ? 0 : rest[other].count)
      }
    }
    content.rows = rest.filter { !$0.isEmpty }
    layOut(&content)
  }
}
