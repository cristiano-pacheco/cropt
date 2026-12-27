import CoreGraphics
import Foundation
import Testing

/// A known tall page, seen through a window that shows only a part of it, as when a user scrolls.
struct ScrollingPage: Equatable {
  /// The colour of each pixel from left to right: red, green and blue packed in one number.
  typealias Row = [UInt32]

  static let white: UInt32 = 0xFFFFFF
  var rows: [Row]

  init(rows: [Row]) {
    self.rows = rows
  }

  /// Reads an image back.
  init(_ image: CGImage) throws {
    rows = try KnownImage.rows(of: image).map { row in
      row.map { UInt32($0.red) << 16 | UInt32($0.green) << 8 | UInt32($0.blue) }
    }
  }

  // MARK: Making pages

  /// Lines of made-up words, 12 pixels high with 6 blank pixels between them. The same `seed`
  /// always gives the same page.
  static func text(lines: Int, width: Int = 160, seed: UInt64 = 1) -> ScrollingPage {
    var random = SeededRandom(state: seed)
    return ScrollingPage(rows: (0..<lines).flatMap { _ in line(width: width, using: &random) })
  }

  /// The same line again and again, as in an empty table.
  static func repeatedLine(_ count: Int) -> ScrollingPage {
    let line = text(lines: 1, seed: 7).rows
    return ScrollingPage(rows: (0..<count).flatMap { _ in line })
  }

  /// The same line again and again, except for a small number at its start, as in a log or a list.
  static func numberedLines(_ count: Int) -> ScrollingPage {
    var page = repeatedLine(count)
    var random = SeededRandom(state: 3)
    for line in 0..<count {
      for row in 0..<9 {
        for column in 2..<9 { page.rows[line * 18 + row][column] = random.ink() }
      }
    }
    return page
  }

  /// A block of one colour.
  static func block(_ color: UInt32, width: Int = 160, height: Int) -> ScrollingPage {
    ScrollingPage(rows: Array(repeating: Array(repeating: color, count: width), count: height))
  }

  static func + (top: ScrollingPage, bottom: ScrollingPage) -> ScrollingPage {
    ScrollingPage(rows: top.rows + bottom.rows)
  }

  private static func line(width: Int, using random: inout SeededRandom) -> [Row] {
    let words = (0..<12).map { _ in (0..<width).map { _ in random.ink() } }
    return words + block(white, width: width, height: 6).rows
  }

  // MARK: Looking at pages

  /// What a window `height` pixels high shows after scrolling down by `top` pixels.
  func window(at top: Int, height: Int = 120) -> ScrollingPage {
    ScrollingPage(rows: Array(rows[top..<(top + height)]))
  }

  /// Puts `other` over this page, as a fixed header or a floating button would be.
  func covered(by other: ScrollingPage, row: Int, column: Int = 0) -> ScrollingPage {
    var page = self
    for (offset, pixels) in other.rows.enumerated() {
      page.rows[row + offset].replaceSubrange(column..<(column + pixels.count), with: pixels)
    }
    return page
  }

  func image() throws -> CGImage {
    var bytes = Data()
    for pixel in rows.joined() {
      bytes.append(contentsOf: [
        UInt8(pixel >> 16 & 0xFF), UInt8(pixel >> 8 & 0xFF), UInt8(pixel & 0xFF), 255,
      ])
    }
    let width = try #require(rows.first?.count)
    let provider = try #require(CGDataProvider(data: bytes as CFData))
    let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let image = unsafe CGImage(
      width: width, height: rows.count, bitsPerComponent: 8, bitsPerPixel: 32,
      bytesPerRow: width * 4, space: colorSpace,
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
      provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    return try #require(image)
  }
}

/// Random numbers that are the same on every run.
struct SeededRandom: RandomNumberGenerator {
  var state: UInt64

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var value = state
    value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
    value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
    return value ^ (value >> 31)
  }

  /// Dark ink about one time in three, and paper otherwise.
  mutating func ink() -> UInt32 {
    next() % 3 == 0 ? UInt32(next() % 0x60) * 0x010101 : ScrollingPage.white
  }
}
