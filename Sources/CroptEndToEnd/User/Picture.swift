import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

@testable import CroptCore

/// An image as plain pixels, to compare one by one. All of it is in sRGB.
struct Picture {
  struct Pixel: Equatable {
    var red, green, blue: UInt8
    var alpha: UInt8 = 255

    init(_ red: UInt8, _ green: UInt8, _ blue: UInt8, alpha: UInt8 = 255) {
      (self.red, self.green, self.blue, self.alpha) = (red, green, blue, alpha)
    }
  }

  let width: Int
  let height: Int
  /// Red, green, blue and opacity of each pixel, in rows from the top.
  private var bytes: [UInt8]

  var bounds: CGRect { CGRect(x: 0, y: 0, width: width, height: height) }

  private init(width: Int, height: Int, bytes: [UInt8]) {
    self.width = width
    self.height = height
    self.bytes = bytes
  }

  /// A picture in which every pixel says where it is: red and green have the low parts of the
  /// column and the row, and blue the high parts. It can have at most 4096 × 4096 pixels.
  static func ofPlaces(width: Int, height: Int) -> Picture? {
    let side = 256
    let tile = Picture(
      width: side, height: side,
      bytes: (0..<side).flatMap { y in (0..<side).flatMap { x in [UInt8(x), UInt8(y), 0, 255] } })
    guard let tile = tile.image, let context = makeContext(width: width, height: height) else {
      return nil
    }
    context.interpolationQuality = .none
    // Quicker than setting each pixel, which takes seconds in a debug build.
    for row in 0...(height / side) {
      for column in 0...(width / side) {
        let place = CGRect(
          x: column * side, y: height - (row + 1) * side, width: side, height: side)
        context.setBlendMode(.normal)
        context.draw(tile, in: place)
        context.setBlendMode(.plusLighter)
        context.setFillColor(
          CGColor(srgbRed: 0, green: 0, blue: CGFloat(column * 16 + row) / 255, alpha: 1))
        context.fill(place)
      }
    }
    return context.makeImage().flatMap(Picture.init)
  }

  /// A picture of one colour, given as `0xRRGGBB`.
  static func plain(_ color: Int, width: Int, height: Int) -> Picture {
    let pixel = [UInt8(color >> 16 & 0xFF), UInt8(color >> 8 & 0xFF), UInt8(color & 0xFF), 255]
    let bytes = [[UInt8]](repeating: pixel, count: width * height).flatMap { $0 }
    return Picture(width: width, height: height, bytes: bytes)
  }

  /// Where a pixel of this colour comes first, in rows from the top, or `nil` without one.
  func firstPlace(of color: Int) -> CGPoint? {
    let wanted = Pixel(
      UInt8(color >> 16 & 0xFF), UInt8(color >> 8 & 0xFF), UInt8(color & 0xFF))
    let index = (0..<(width * height)).first { self[$0 % width, $0 / width] == wanted }
    return index.map { CGPoint(x: $0 % width, y: $0 / width) }
  }

  init?(_ image: CGImage) {
    let context = Self.makeContext(width: image.width, height: image.height)
    context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    guard let drawn = context?.makeImage(), let data = drawn.dataProvider?.data as Data? else {
      return nil
    }
    width = image.width
    height = image.height
    // Core Graphics may leave a gap after each row.
    let (length, used) = (drawn.bytesPerRow, image.width * 4)
    let all = [UInt8](data)
    guard all.count >= length * image.height else { return nil }
    bytes = (0..<image.height).flatMap { all[($0 * length)..<($0 * length + used)] }
  }

  /// Reads a PNG or JPG as the app that opens it would.
  init?(_ data: Data) {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { return nil }
    self.init(image)
  }

  init(contentsOf file: URL) throws {
    guard let picture = Picture(try Data(contentsOf: file)) else {
      throw Failure("\(file.lastPathComponent) is not an image")
    }
    self = picture
  }

  /// `nil` when macOS has no memory for it.
  var image: CGImage? {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let provider = CGDataProvider(data: Data(bytes) as CFData)
    else { return nil }
    return unsafe CGImage(
      width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
      space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
      provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
  }

  private static func makeContext(width: Int, height: Int) -> CGContext? {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
    return .canvas(
      width: width, height: height, in: space, layout: CGImageAlphaInfo.premultipliedLast.rawValue)
  }

  subscript(x: Int, y: Int) -> Pixel {
    get {
      let start = (y * width + x) * 4
      return Pixel(bytes[start], bytes[start + 1], bytes[start + 2], alpha: bytes[start + 3])
    }
    set {
      let start = (y * width + x) * 4
      bytes[start] = newValue.red
      bytes[start + 1] = newValue.green
      bytes[start + 2] = newValue.blue
      bytes[start + 3] = newValue.alpha
    }
  }

  func hasSameRow(_ y: Int, as other: Picture) -> Bool { row(y) == other.row(y) }

  /// The same with `color` and `picture` behind it, for a window that is clear in parts.
  func over(_ color: CGColor, and picture: Picture? = nil) -> Picture? {
    guard let image, let context = Self.makeContext(width: width, height: height) else {
      return nil
    }
    context.setFillColor(color)
    context.fill(bounds)
    if let behind = picture?.image { context.draw(behind, in: bounds) }
    context.draw(image, in: bounds)
    return context.makeImage().flatMap(Picture.init)
  }

  /// The same, mostly white.
  func paled() -> Picture {
    let pale = over(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)) ?? self
    guard let image = pale.image,
      let context = Self.makeContext(width: width, height: height)
    else { return self }
    context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
    context.fill(bounds)
    context.setAlpha(0.3)
    context.draw(image, in: bounds)
    return context.makeImage().flatMap(Picture.init) ?? self
  }

  /// This picture with black at `rect`, to compare only the rest.
  func covering(_ rect: CGRect) -> Picture {
    var copy = self
    for y in Int(rect.minY)..<Int(rect.maxY) {
      let start = (y * width + Int(rect.minX)) * 4
      let black = (0..<Int(rect.width)).flatMap { _ in [0, 0, 0, 255] as [UInt8] }
      copy.bytes.replaceSubrange(start..<(start + black.count), with: black)
    }
    return copy
  }

  /// The part at `rect`, in whole pixels from the top left corner.
  func cropped(to rect: CGRect) -> Picture {
    let (left, right) = (Int(rect.minX), Int(rect.maxX))
    let rows = (Int(rect.minY)..<Int(rect.maxY)).flatMap { row($0)[(left * 4)..<(right * 4)] }
    return Picture(width: right - left, height: Int(rect.height), bytes: rows)
  }

  private func row(_ y: Int) -> [UInt8] {
    Array(bytes[(y * width * 4)..<((y + 1) * width * 4)])
  }

  /// The smallest rectangle around the pixels that differ, and how many there are, or `nil` when
  /// both are the same. Both must have the same size.
  func difference(from other: Picture) -> (area: CGRect, count: Int)? {
    guard bytes != other.bytes else { return nil }
    var area = CGRect.null
    var count = 0
    for y in 0..<height where row(y) != other.row(y) {
      for x in 0..<width where self[x, y] != other[x, y] {
        area = area.union(CGRect(x: x, y: y, width: 1, height: 1))
        count += 1
      }
    }
    return (area, count)
  }

  func write(to file: URL) throws {
    let data = NSMutableData()
    guard let image,
      let destination = CGImageDestinationCreateWithData(
        data, UTType.png.identifier as CFString, 1, nil)
    else { throw Failure("macOS cannot write \(file.lastPathComponent)") }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
      throw Failure("macOS cannot write \(file.lastPathComponent)")
    }
    try (data as Data).write(to: file)
  }
}
