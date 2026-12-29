import CoreGraphics
import CryptoKit
import Foundation
import Synchronization

/// Decides the randomness of the Redactions of one Capture.
///
/// It is new for each Capture, from the system's generator, and stays the same as long as Cropt has
/// that Capture, also when its Editor closes and opens again. A new one each time would let someone
/// average several Exports. It is never written anywhere.
struct RedactionKey: Equatable, Sendable {
  fileprivate let value = SymmetricKey(size: .bits256)
}

/// The only thing a Redaction may know about what it hides: one inexact colour for each large cell.
///
/// The cells are a fixed grid over the whole image. The colour of one is the average of all of it,
/// changed at random. Whatever is drawn from these colours can give away no more than they do. The
/// grid and the randomness belong to the Capture, not to a Redaction, so moving, resizing or
/// repeating one does not measure the same place again in another way.
final class RedactionColors: Sendable {
  /// One cell of the grid, counted from the top left corner of the image.
  struct Cell: Hashable {
    let column: Int
    let row: Int
  }

  /// Red, green and blue from 0 to 255.
  typealias Color = SIMD3<Float>

  /// The side of the smallest cell, in points. About nine letters of normal text fit in its width.
  static let smallestCell: CGFloat = 64
  /// How many tiles of a `RedactionMosaic` fit in the side of a cell.
  static let tilesPerCell = 8
  /// How far each part of a cell's colour moves at most, up or down.
  private static let shift: Float = 32
  /// Grey, for what macOS could not read and for what is not there.
  static let unknown = Color(repeating: 128)

  private let pixelsPerPoint: CGFloat
  private let key: SymmetricKey
  /// Averaging takes long, and the window draws at every scroll step.
  private let cache = Mutex<[AnnotationID: CachedColors]>([:])

  /// The colours beneath one Redaction, as long as nothing that changes them does.
  private struct CachedColors {
    let source: Source
    var colors: [Cell: Color] = [:]
  }

  /// All that decides the colours beneath one Redaction, besides the image.
  private struct Source: Equatable {
    let cellSize: Int
    let countBelow: Int
    /// The Annotations below, and those above that change the whole image. The darkening of all
    /// Spotlights lies where the lowest one is, so one above can change what is beneath.
    let annotations: [any Annotation]

    init(beneath redaction: RedactionAnnotation, among all: [any Annotation], cellSize: Int) {
      self.cellSize = cellSize
      let below = all.prefix { $0.id != redaction.id }
      countBelow = below.count
      annotations = below + all.dropFirst(below.count).filter { $0.bounds == .infinite }
    }

    static func == (one: Source, other: Source) -> Bool {
      one.cellSize == other.cellSize && one.countBelow == other.countBelow
        && one.annotations.isEqual(to: other.annotations)
    }
  }

  /// Prepares for an image with this many pixels for each point of its display.
  init(pixelsPerPoint: CGFloat, key: RedactionKey) {
    self.key = key.value
    self.pixelsPerPoint = max(1, pixelsPerPoint)
  }

  /// The side of a cell for `redaction`, in pixels.
  ///
  /// It is at least twice the shorter side of the box, up to the largest size, because a tall box
  /// may hide large letters. Each size is twice the one before.
  func cellSize(for redaction: RedactionAnnotation) -> Int {
    let tile = (Self.smallestCell * pixelsPerPoint / CGFloat(Self.tilesPerCell)).rounded(.up)
    let smallest = Int(tile) * Self.tilesPerCell
    let chosen: Int =
      switch redaction.style[.strength] {
      case .strongest: 4
      case .stronger: 2
      default: 1
      }
    let side = Int(min(redaction.box.width, redaction.box.height))
    var fitting = 1
    if 2 * side > smallest { fitting = 2 }
    if side > smallest { fitting = 4 }
    return smallest * max(chosen, fitting)
  }

  /// The colours of the cells in `columns` and `rows`, beneath `redaction`.
  func colors(
    beneath redaction: RedactionAnnotation, columns: ClosedRange<Int>, rows: ClosedRange<Int>,
    on canvas: AnnotationCanvas
  ) -> [Cell: Color] {
    let size = cellSize(for: redaction)
    let source = Source(beneath: redaction, among: canvas.annotations, cellSize: size)
    let cached = cache.withLock { $0[redaction.id] }
    var colors = cached?.source == source ? cached?.colors ?? [:] : [:]

    // Not under the lock: what is beneath may be another Redaction, which asks here too.
    var hasNew = false
    for row in rows {
      let missing = columns.filter { colors[Cell(column: $0, row: row)] == nil }
      guard !missing.isEmpty else { continue }
      hasNew = true
      let areas = missing.map {
        measuredArea(of: Cell(column: $0, row: row), size: size, in: canvas.imageBounds)
      }
      let strip = areas.reduce(CGRect.null) { $0.union($1) }
      let sums = canvas.pixelsBeneath(in: strip)?.sumsOfColors(
        in: areas.map { Int($0.minX - strip.minX)..<Int($0.maxX - strip.minX) })
      for (index, column) in missing.enumerated() {
        let cell = Cell(column: column, row: row)
        guard let sums else {
          colors[cell] = Self.unknown
          continue
        }
        colors[cell] = randomizedColor(of: sums[index], cell: cell, size: size)
      }
    }
    guard hasNew else { return colors }
    let result = colors
    cache.withLock { $0[redaction.id] = CachedColors(source: source, colors: result) }
    return colors
  }

  /// The pixels whose average a cell shows.
  ///
  /// At the right and bottom edges of the image, only a part of the cell may be left. An average of
  /// few pixels tells much about each one, so the area moves back until all of it is in the image.
  private func measuredArea(of cell: Cell, size: Int, in image: CGRect) -> CGRect {
    CGRect(
      x: max(0, min(cell.column * size, Int(image.width) - size)),
      y: max(0, min(cell.row * size, Int(image.height) - size)), width: size, height: size
    )
    .intersection(image)
  }

  /// The average of a cell, with its random change. The same pixels always give the same colour,
  /// and other pixels an unrelated change, so two Exports cannot be subtracted to remove it.
  private func randomizedColor(of sum: ColorSum, cell: Cell, size: Int) -> Color {
    let random = random(
      for: .cell, [size, cell.column, cell.row, sum.red, sum.green, sum.blue])
    // In an image smaller than the cell, grey pixels take the place of those that are missing.
    let missing = Self.unknown * Float(size * size - sum.count)
    let average =
      (Color(Float(sum.red), Float(sum.green), Float(sum.blue)) + missing) / Float(size * size)
    let color = average + Color(random[0], random[1], random[2]) * Self.shift
    return color.clamped(lowerBound: Color(repeating: 0), upperBound: Color(repeating: 255))
  }

  /// What random numbers are for. Different uses never get the same ones.
  enum RandomUse: Int {
    case cell
    case tiles
  }

  /// How many numbers `random` gives.
  static let randomCount = SHA256.byteCount / 2

  /// Random numbers from -1 to 1. The same `input` gives the same ones for this Capture, and
  /// nobody can calculate them without its key.
  func random(for use: RandomUse, _ input: [Int]) -> [Float] {
    var message = Data(capacity: (input.count + 1) * 8)
    for number in [use.rawValue] + input {
      let bits = UInt64(bitPattern: Int64(number))
      for byte in 0..<8 { message.append(UInt8(truncatingIfNeeded: bits >> (UInt64(byte) * 8))) }
    }
    let bytes = Array(HMAC<SHA256>.authenticationCode(for: message, using: key))
    return stride(from: 0, to: bytes.count, by: 2).map {
      Float(Int(bytes[$0]) << 8 | Int(bytes[$0 + 1])) / 32767.5 - 1
    }
  }
}

/// The sum of the colours of many pixels.
private struct ColorSum {
  var red = 0
  var green = 0
  var blue = 0
  var count = 0
}

extension CGImage {
  /// Adds up the colours of the pixels in each range of columns. Returns `nil` when macOS cannot
  /// draw the image.
  fileprivate func sumsOfColors(in ranges: [Range<Int>]) -> [ColorSum]? {
    guard let pixels = RedactionBitmap.pixels(of: self) else { return nil }
    return ranges.map { columns in
      var sum = ColorSum()
      for row in 0..<height {
        // Small numbers that fit in 32 bits for one row, which is faster.
        var red: UInt32 = 0
        var green: UInt32 = 0
        var blue: UInt32 = 0
        let start = row * width
        for pixel in pixels[(start + columns.lowerBound)..<(start + columns.upperBound)] {
          red &+= (pixel >> 16) & 255
          green &+= (pixel >> 8) & 255
          blue &+= pixel & 255
        }
        sum.red += Int(red)
        sum.green += Int(green)
        sum.blue += Int(blue)
      }
      sum.count = height * columns.count
      return sum
    }
  }
}
