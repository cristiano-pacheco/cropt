import CoreGraphics
import CryptoKit
import Foundation
import Synchronization

/// The only thing a Redaction may know about what it hides: one inexact colour for each large cell.
///
/// The cells are a fixed grid over the whole image. The colour of one is the average of all of it,
/// changed at random. Whatever is drawn from these colours can give away no more than they do. The
/// grid and the randomness belong to the Editor, not to a Redaction, so moving, resizing or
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
  /// The colour of a cell that macOS could not read.
  private static let unknown = Color(repeating: 128)

  private let pixelsPerPoint: CGFloat
  /// New for each Editor, from the system's generator. It is never written anywhere.
  private let key = SymmetricKey(size: .bits256)
  /// Averaging takes long, and the window draws at every scroll step.
  private let known = Mutex<[AnnotationID: Known]>([:])

  /// The colours beneath one Redaction, as long as nothing beneath it changes.
  private struct Known {
    let annotationsBelow: [any Annotation]
    let cellSize: Int
    var colors: [Cell: Color] = [:]

    func isValid(below annotations: [any Annotation], cellSize: Int) -> Bool {
      self.cellSize == cellSize && annotationsBelow.count == annotations.count
        && zip(annotationsBelow, annotations).allSatisfy { $0.isEqual(to: $1) }
    }
  }

  /// Prepares for an image with this many pixels for each point of its display.
  init(pixelsPerPoint: CGFloat) {
    self.pixelsPerPoint = max(1, pixelsPerPoint)
  }

  /// The side of a cell for `redaction`, in pixels.
  ///
  /// It grows with the shorter side of the box, because a tall box may hide large letters. Each size
  /// is twice the one before.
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
    let fitting = side > 2 * smallest ? 4 : side > smallest ? 2 : 1
    return smallest * max(chosen, fitting)
  }

  /// The colours of the cells in `columns` and `rows`, beneath `redaction`.
  func colors(
    beneath redaction: RedactionAnnotation, columns: ClosedRange<Int>, rows: ClosedRange<Int>,
    on canvas: AnnotationCanvas
  ) -> [Cell: Color] {
    let size = cellSize(for: redaction)
    let below = Array(canvas.annotations.prefix { $0.id != redaction.id })
    var colors =
      known.withLock { known in
        known[redaction.id].flatMap { $0.isValid(below: below, cellSize: size) ? $0.colors : nil }
      } ?? [:]

    // Not under the lock: what is beneath may be another Redaction, which asks here too.
    var hasNew = false
    for row in rows {
      let missing = columns.filter { colors[Cell(column: $0, row: row)] == nil }
      guard let first = missing.first, let last = missing.last else { continue }
      hasNew = true
      let strip = canvas.pixelArea(
        of: CGRect(
          x: first * size, y: row * size, width: (last - first + 1) * size, height: size))
      let sums = canvas.pixelsBeneath(in: strip)?.sumsOfColors(inColumnsOf: size)
      for column in missing {
        let cell = Cell(column: column, row: row)
        let index = column - first
        guard let sums, sums.indices.contains(index), sums[index].count > 0 else {
          colors[cell] = Self.unknown
          continue
        }
        colors[cell] = blurredColor(of: sums[index], cell: cell, size: size)
      }
    }
    guard hasNew else { return colors }
    let result = colors
    known.withLock {
      $0[redaction.id] = Known(annotationsBelow: below, cellSize: size, colors: result)
    }
    return colors
  }

  /// The average of a cell, with its random change. The same pixels always give the same colour, and
  /// other pixels an unrelated change, so two Exports cannot be subtracted to remove it.
  private func blurredColor(of sum: ColorSum, cell: Cell, size: Int) -> Color {
    let random = random(for: [0, size, cell.column, cell.row, sum.red, sum.green, sum.blue])
    let average = Color(Float(sum.red), Float(sum.green), Float(sum.blue)) / Float(sum.count)
    let color = average + Color(random[0], random[1], random[2]) * Self.shift
    return color.clamped(lowerBound: Color(repeating: 0), upperBound: Color(repeating: 255))
  }

  /// 16 random numbers from -1 to 1. The same `input` gives the same ones in this Editor, and nobody
  /// can calculate them without its key.
  func random(for input: [Int]) -> [Float] {
    var message = Data(capacity: input.count * 8)
    for number in input {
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
struct ColorSum {
  var red = 0
  var green = 0
  var blue = 0
  var count = 0
}

extension CGImage {
  /// Adds up the colours of the pixels in each group of `size` columns, on white where the image is
  /// transparent. Returns `nil` when macOS cannot draw the image.
  func sumsOfColors(inColumnsOf size: Int) -> [ColorSum]? {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
    let area = CGRect(x: 0, y: 0, width: width, height: height)
    var pixels = [UInt32](repeating: 0, count: width * height)
    // The canvas writes straight into `pixels`, and does not outlive this closure.
    let isDrawn = unsafe pixels.withUnsafeMutableBytes { bytes in
      guard
        let canvas = unsafe CGContext(
          data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
          bytesPerRow: width * 4, space: space,
          bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
            | CGBitmapInfo.byteOrder32Little.rawValue)
      else { return false }
      canvas.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
      canvas.fill(area)
      canvas.interpolationQuality = .none
      canvas.draw(self, in: area)
      return true
    }
    guard isDrawn else { return nil }

    var sums = [ColorSum](repeating: ColorSum(), count: (width + size - 1) / size)
    for row in 0..<height {
      for index in sums.indices {
        // Small numbers that fit in 32 bits for one row, which is faster.
        var red: UInt32 = 0
        var green: UInt32 = 0
        var blue: UInt32 = 0
        let start = row * width + index * size
        let end = row * width + min((index + 1) * size, width)
        for pixel in pixels[start..<end] {
          red &+= (pixel >> 16) & 255
          green &+= (pixel >> 8) & 255
          blue &+= pixel & 255
        }
        sums[index].red += Int(red)
        sums[index].green += Int(green)
        sums[index].blue += Int(blue)
        sums[index].count += end - start
      }
    }
    return sums
  }
}
