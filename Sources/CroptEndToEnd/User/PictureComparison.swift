import CoreGraphics

/// Looks for a difference between two pictures that a person would see.
///
/// Every Mac draws the edge of a letter or a curve a little differently. So a pixel is right when
/// its colour is one that `wanted` has there or in a pixel beside it. A colour that changed, or
/// something that is gone or moved by 2 points, is not.
struct PictureComparison {
  /// How far each of red, green and blue may be away, of 255.
  static let tolerance = 8
  /// The side of the squares in which wrong pixels are counted, so a small icon in a large window
  /// weighs as much as in a small one.
  static let blockSide = 12
  /// How many wrong pixels one square may have.
  static let limit = 4

  private let wanted: Picture
  private let actual: Picture
  /// Where a pixel is wrong.
  private(set) var wrong: [(x: Int, y: Int)] = []

  init(_ actual: Picture, with wanted: Picture) {
    (self.actual, self.wanted) = (actual, wanted)
    guard hasSameSize else { return }
    for y in 0..<actual.height where !actual.hasSameRow(y, as: wanted) {
      for x in 0..<actual.width where actual[x, y] != wanted[x, y] && !isRight(x, y) {
        wrong.append((x, y))
      }
    }
  }

  private var hasSameSize: Bool {
    actual.width == wanted.width && actual.height == wanted.height
  }

  /// What a person would see, or `nil` when both look the same.
  var difference: String? {
    guard hasSameSize else {
      return "should be \(wanted.width) × \(wanted.height) pixels but is "
        + "\(actual.width) × \(actual.height)"
    }
    var blocks: [Int: Int] = [:]
    for (x, y) in wrong {
      blocks[y / Self.blockSide * 10_000 + x / Self.blockSide, default: 0] += 1
    }
    guard let worst = blocks.max(by: { $0.value < $1.value }), worst.value > Self.limit else {
      return nil
    }
    let place = (worst.key % 10_000 * Self.blockSide, worst.key / 10_000 * Self.blockSide)
    return "looks different: \(wrong.count) pixels, most of them at x \(place.0), y \(place.1)"
  }

  /// The actual picture, pale, with red where it is wrong.
  var picture: Picture {
    var picture = actual.paled()
    for (x, y) in wrong { picture[x, y] = Picture.Pixel(230, 0, 0) }
    return picture
  }

  /// In both directions: something that is gone leaves colours that `wanted` also has nearby.
  private func isRight(_ x: Int, _ y: Int) -> Bool {
    isNear(actual[x, y], to: wanted, x, y) && isNear(wanted[x, y], to: actual, x, y)
  }

  /// Whether `pixel` lies between the darkest and the brightest colour around (`x`, `y`).
  private func isNear(_ pixel: Picture.Pixel, to picture: Picture, _ x: Int, _ y: Int) -> Bool {
    var (least, most) = (picture[x, y], picture[x, y])
    for row in max(0, y - 1)...min(picture.height - 1, y + 1) {
      for column in max(0, x - 1)...min(picture.width - 1, x + 1) {
        let other = picture[column, row]
        least.red = min(least.red, other.red)
        least.green = min(least.green, other.green)
        least.blue = min(least.blue, other.blue)
        most.red = max(most.red, other.red)
        most.green = max(most.green, other.green)
        most.blue = max(most.blue, other.blue)
      }
    }
    func fits(_ value: UInt8, _ least: UInt8, _ most: UInt8) -> Bool {
      Int(value) >= Int(least) - Self.tolerance && Int(value) <= Int(most) + Self.tolerance
    }
    return fits(pixel.red, least.red, most.red) && fits(pixel.green, least.green, most.green)
      && fits(pixel.blue, least.blue, most.blue)
  }
}
