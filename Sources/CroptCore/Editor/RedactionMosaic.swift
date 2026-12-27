import CoreGraphics

/// The picture of a Redaction: tiles whose colours come from `RedactionColors` and from chance.
///
/// It never sees the image. The tiles look finer than what is known about the hidden pixels, but
/// they only repeat the colours of the large cells with random changes.
struct RedactionMosaic {
  private typealias Color = RedactionColors.Color
  private typealias Cell = RedactionColors.Cell

  /// How much brighter or darker a tile gets at most.
  private static let shift: Float = 20
  /// How many pixels the blurred picture has for the side of a tile.
  private static let stepsPerTile = 4

  /// Where the picture goes, in pixels of the original image. It is larger than what is visible, so
  /// that smoothing never reaches its edges.
  let area: CGRect

  private let columns: Int
  private let rows: Int
  /// In rows, from the top left corner of `area`.
  private let tiles: [Color]

  /// Makes the tiles that cover `visible`, which is a part of `redaction`. Returns `nil` when it is
  /// outside the image.
  init?(of redaction: RedactionAnnotation, showing visible: CGRect, on canvas: AnnotationCanvas) {
    let source = canvas.redactions
    let hidden = redaction.box.intersection(canvas.imageBounds)
    guard !hidden.isEmpty else { return nil }
    let cellSize = source.cellSize(for: redaction)
    let tileSize = cellSize / RedactionColors.tilesPerCell

    func range(from low: CGFloat, to high: CGFloat, of size: Int) -> ClosedRange<Int> {
      let first = Int((low / CGFloat(size)).rounded(.down))
      return first...max(first, Int((high / CGFloat(size)).rounded(.up)) - 1)
    }
    // One more on each side, for the smoothing.
    let tileColumns = range(from: visible.minX, to: visible.maxX, of: tileSize)
    let tileRows = range(from: visible.minY, to: visible.maxY, of: tileSize)
    let firstColumn = tileColumns.lowerBound - 1
    let firstRow = tileRows.lowerBound - 1
    columns = tileColumns.count + 2
    rows = tileRows.count + 2
    area = CGRect(
      x: firstColumn * tileSize, y: firstRow * tileSize, width: columns * tileSize,
      height: rows * tileSize)

    // Only the cells that the Redaction touches, or a crop beside it would show a trace.
    let cellColumns = range(from: hidden.minX, to: hidden.maxX, of: cellSize)
    let cellRows = range(from: hidden.minY, to: hidden.maxY, of: cellSize)
    let across = (0..<columns).map { NearestCells(to: firstColumn + $0, in: cellColumns) }
    let down = (0..<rows).map { NearestCells(to: firstRow + $0, in: cellRows) }
    guard let left = across.first, let right = across.last, let top = down.first,
      let bottom = down.last
    else { return nil }
    let colors = source.colors(
      beneath: redaction, columns: left.first...right.second, rows: top.first...bottom.second,
      on: canvas)

    var tiles: [Color] = []
    tiles.reserveCapacity(columns * rows)
    for (row, vertical) in down.enumerated() {
      // From -1 to 1, for the tiles of this row. Each calculation gives a block of them.
      let blockSize = RedactionColors.randomCount
      let firstBlock = firstColumn.dividedRoundingDown(by: blockSize)
      let lastBlock = (firstColumn + columns - 1).dividedRoundingDown(by: blockSize)
      let random = (firstBlock...lastBlock).flatMap {
        source.random(for: .tiles, [cellSize, $0, firstRow + row])
      }
      for (column, horizontal) in across.enumerated() {
        let color = Self.color(horizontal, vertical, in: colors)
        let change = random[firstColumn + column - firstBlock * blockSize] * Self.shift
        // A little greyer, so there is room for the change and tiles on white can be seen.
        let room = 255 - 2 * Self.shift
        tiles.append(color * (room / 255) + Color(repeating: Self.shift + change))
      }
    }
    self.tiles = tiles
  }

  /// The two cells in one direction between whose middles a tile lies.
  private struct NearestCells {
    let first: Int
    let second: Int
    /// How much of the second one to use, from 0 to 1.
    let partOfSecond: Float

    init(to tile: Int, in cells: ClosedRange<Int>) {
      let position = (Float(tile) + 0.5) / Float(RedactionColors.tilesPerCell) - 0.5
      let whole = position.rounded(.down)
      first = min(max(Int(whole), cells.lowerBound), cells.upperBound)
      second = min(max(Int(whole) + 1, cells.lowerBound), cells.upperBound)
      partOfSecond = position - whole
    }
  }

  /// Mixes the colours of the four cells around a tile.
  private static func color(
    _ horizontal: NearestCells, _ vertical: NearestCells, in colors: [Cell: Color]
  ) -> Color {
    func color(inRow row: Int) -> Color {
      let left = colors[Cell(column: horizontal.first, row: row)] ?? RedactionColors.unknown
      let right = colors[Cell(column: horizontal.second, row: row)] ?? RedactionColors.unknown
      return left + (right - left) * horizontal.partOfSecond
    }
    let upper = color(inRow: vertical.first)
    return upper + (color(inRow: vertical.second) - upper) * vertical.partOfSecond
  }

  /// One pixel for each tile.
  func image() -> CGImage? {
    RedactionBitmap.image(of: tiles, width: columns, height: rows)
  }

  /// The same tiles, melted into each other.
  func blurredImage() -> CGImage? {
    let across = (0..<(columns * Self.stepsPerTile)).map { Self.neighbours(at: $0, of: columns) }
    let down = (0..<(rows * Self.stepsPerTile)).map { Self.neighbours(at: $0, of: rows) }
    var wide: [Color] = []
    wide.reserveCapacity(across.count * rows)
    for row in 0..<rows {
      for near in across {
        wide.append(
          tiles[row * columns + near.before] * near.parts.x
            + tiles[row * columns + near.middle] * near.parts.y
            + tiles[row * columns + near.after] * near.parts.z)
      }
    }
    var pixels: [Color] = []
    pixels.reserveCapacity(across.count * down.count)
    for near in down {
      for column in across.indices {
        pixels.append(
          wide[near.before * across.count + column] * near.parts.x
            + wide[near.middle * across.count + column] * near.parts.y
            + wide[near.after * across.count + column] * near.parts.z)
      }
    }
    return RedactionBitmap.image(of: pixels, width: across.count, height: down.count)
  }

  /// The three tiles that a step of the blurred picture is mixed from, and how much of each.
  private static func neighbours(
    at step: Int, of count: Int
  ) -> (before: Int, middle: Int, after: Int, parts: SIMD3<Float>) {
    let tile = step / stepsPerTile
    let part = (Float(step % stepsPerTile) + 0.5) / Float(stepsPerTile)
    // A quadratic B-spline: a curve without corners through all tiles.
    let before = (1 - part) * (1 - part) / 2
    let after = part * part / 2
    return (
      max(tile - 1, 0), tile, min(tile + 1, count - 1), SIMD3(before, 1 - before - after, after)
    )
  }
}

extension Int {
  /// Divides and rounds down, also below zero, where `/` would round up.
  fileprivate func dividedRoundingDown(by divisor: Int) -> Int {
    Int((Double(self) / Double(divisor)).rounded(.down))
  }
}
