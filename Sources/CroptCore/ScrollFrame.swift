import CoreGraphics
import Foundation

/// What the area showed at one moment of a Scrolling Capture, ready for comparing.
///
/// Every row is a list of tiles. A tile is 16 pixels side by side, compared together.
struct ScrollFrame: Sendable {
  /// 64 bytes: 16 pixels of 4 bytes.
  typealias Tile = PackedBytes
  /// 64 bytes: the average brightness of 64 equal parts of a row. Comparing these first is fast.
  typealias Summary = PackedBytes

  static let pixelsPerTile = 16
  static let bytesPerPixel = 4
  static let bytesPerTile = pixelsPerTile * bytesPerPixel
  /// How much a colour may change, from 0 to 255, and still count as the same.
  static let tolerance: UInt8 = 8
  /// The same for something that stays in place, such as a see-through header. It changes a little
  /// when content passes behind it.
  static let seeThroughTolerance: UInt8 = 48
  /// The most tiles that a scroll bar covers side by side.
  static let scrollBarTiles = 2
  private static let partsPerSummary = 64

  /// The layout of the pixels: the one macOS uses for the screen, so copying is fast.
  static let bitmapInfo = CGBitmapInfo(
    rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)

  let width: Int
  let height: Int
  let tilesPerRow: Int
  let colorSpace: CGColorSpace
  /// All the tiles, row after row from the top. Pixels past the right edge are 0.
  let tiles: [Tile]
  let summaries: [Summary]
  /// Whether each row differs from the row above. Blank rows do not, so they prove nothing about
  /// where a frame belongs.
  let hasDetail: [Bool]

  var bytesPerRow: Int { tilesPerRow * Self.bytesPerTile }

  /// The most parts of a summary that a scroll bar changes.
  var scrollBarParts: Int {
    // In a narrow area, several parts share a tile.
    let partsPerTile = (Self.partsPerSummary + tilesPerRow - 1) / tilesPerRow
    return Self.scrollBarTiles * partsPerTile
  }

  func tile(_ tile: Int, row: Int) -> Tile { tiles[row * tilesPerRow + tile] }

  /// Copies the pixels of `image`. Returns `nil` when macOS cannot draw it.
  init?(_ image: CGImage, colorSpace: CGColorSpace? = nil) {
    guard
      let colorSpace = colorSpace ?? Self.rgb(image.colorSpace)
        ?? CGColorSpace(name: CGColorSpace.sRGB)
    else { return nil }
    width = image.width
    height = image.height
    tilesPerRow = (width + Self.pixelsPerTile - 1) / Self.pixelsPerTile
    self.colorSpace = colorSpace

    var tiles = [Tile](repeating: .zero, count: tilesPerRow * height)
    let bytesPerRow = tilesPerRow * Self.bytesPerTile
    // The canvas writes straight into `tiles`, and does not outlive this closure.
    let isDrawn = unsafe tiles.withUnsafeMutableBytes { bytes in
      guard
        let canvas = unsafe CGContext(
          data: bytes.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
          bytesPerRow: bytesPerRow, space: colorSpace, bitmapInfo: Self.bitmapInfo.rawValue)
      else { return false }
      canvas.setBlendMode(.copy)
      canvas.interpolationQuality = .none
      canvas.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
      return true
    }
    guard isDrawn else { return nil }
    self.tiles = tiles
    summaries = Self.summaries(of: tiles, tilesPerRow: tilesPerRow, height: height)
    hasDetail = Self.detail(in: tiles, tilesPerRow: tilesPerRow, height: height)
  }

  private static func rgb(_ colorSpace: CGColorSpace?) -> CGColorSpace? {
    guard let colorSpace, colorSpace.model == .rgb, colorSpace.supportsOutput else { return nil }
    return colorSpace
  }

  private static func summaries(of tiles: [Tile], tilesPerRow: Int, height: Int) -> [Summary] {
    let parts = partsPerSummary
    // A narrow area has fewer tiles than parts. Then some parts share a tile.
    let ranges = (0..<parts).map { part in
      let first = part * tilesPerRow / parts
      return first..<max(first + 1, (part + 1) * tilesPerRow / parts)
    }
    return (0..<height).map { row in
      var summary = Summary.zero
      for part in 0..<parts {
        var sum = 0
        for tile in ranges[part] { sum += tiles[row * tilesPerRow + tile].sumOfBytes }
        let average = UInt64(sum / (ranges[part].count * bytesPerTile))
        summary[part / 8] |= average << UInt64(8 * (part % 8))
      }
      return summary
    }
  }

  private static func detail(in tiles: [Tile], tilesPerRow: Int, height: Int) -> [Bool] {
    (0..<height).map { row in
      guard row > 0 else { return false }
      let start = row * tilesPerRow
      return (start..<(start + tilesPerRow)).contains {
        tiles[$0].differs(from: tiles[$0 - tilesPerRow], byMoreThan: tolerance)
      }
    }
  }
}
