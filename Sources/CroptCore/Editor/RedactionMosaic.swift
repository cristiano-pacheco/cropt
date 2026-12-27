import CoreGraphics
import Foundation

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
    let across = (0..<columns).map { Self.mix(at: firstColumn + $0, in: cellColumns) }
    let down = (0..<rows).map { Self.mix(at: firstRow + $0, in: cellRows) }
    guard let left = across.first, let right = across.last, let top = down.first,
      let bottom = down.last
    else { return nil }
    let colors = source.colors(
      beneath: redaction, columns: left.first...right.second, rows: top.first...bottom.second,
      on: canvas)

    func color(_ column: Int, _ row: Int) -> Color {
      colors[Cell(column: column, row: row)] ?? Color(repeating: 128)
    }
    var tiles: [Color] = []
    tiles.reserveCapacity(columns * rows)
    for (row, down) in down.enumerated() {
      var random: (block: Int, numbers: [Float])?
      for (column, across) in across.enumerated() {
        let upper =
          color(across.first, down.first) * (1 - across.part)
          + color(across.second, down.first) * across.part
        let lower =
          color(across.first, down.second) * (1 - across.part)
          + color(across.second, down.second) * across.part
        // One calculation gives the numbers of 16 tiles beside each other.
        let position = firstColumn + column
        let block = position >> 4
        if random?.block != block {
          random = (block, source.random(for: [1, cellSize, block, firstRow + row]))
        }
        let change = (random?.numbers[position & 15] ?? 0) * Self.shift
        let color = upper * (1 - down.part) + lower * down.part
        // A little greyer, so there is room for the change and tiles on white can be seen.
        let room = 255 - 2 * Self.shift
        tiles.append(color * (room / 255) + Color(repeating: Self.shift + change))
      }
    }
    self.tiles = tiles
  }

  /// Between which cells the middle of a tile lies, and how near it is to the second.
  private static func mix(
    at tile: Int, in cells: ClosedRange<Int>
  ) -> (first: Int, second: Int, part: Float) {
    let position = (Float(tile) + 0.5) / Float(RedactionColors.tilesPerCell) - 0.5
    let whole = position.rounded(.down)
    let first = min(max(Int(whole), cells.lowerBound), cells.upperBound)
    let second = min(max(Int(whole) + 1, cells.lowerBound), cells.upperBound)
    return (first, second, position - whole)
  }

  /// One pixel for each tile.
  func image() -> CGImage? {
    Self.image(of: tiles, width: columns, height: rows)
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
    return Self.image(of: pixels, width: across.count, height: down.count)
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

  private static func image(of colors: [Color], width: Int, height: Int) -> CGImage? {
    var bytes = Data(capacity: colors.count * 4)
    let limits = (Color(repeating: 0), Color(repeating: 255))
    for color in colors {
      let whole = SIMD3<UInt8>(
        color.clamped(lowerBound: limits.0, upperBound: limits.1), rounding: .toNearestOrEven)
      bytes.append(contentsOf: [whole.x, whole.y, whole.z, 255])
    }
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let provider = CGDataProvider(data: bytes as CFData)
    else { return nil }
    return unsafe CGImage(
      width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
      space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
      provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
  }
}
