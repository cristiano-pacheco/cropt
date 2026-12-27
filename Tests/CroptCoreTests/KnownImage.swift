import CoreGraphics
import Foundation
import ImageIO
import Testing

/// Images whose every pixel says where it came from: red is the column and green is the row.
enum KnownImage {
  /// One pixel, as red, green and blue from 0 to 255.
  struct Pixel: Equatable {
    var red: UInt8
    var green: UInt8
    var blue: UInt8
  }

  /// Makes an image of at most 256x256 pixels. `blue` tells one display from another.
  static func make(width: Int, height: Int, blue: UInt8 = 0) throws -> CGImage {
    var bytes = Data(capacity: width * height * 4)
    for row in 0..<height {
      for column in 0..<width {
        bytes.append(contentsOf: [UInt8(column), UInt8(row), blue, 255])
      }
    }
    return try make(width: width, height: height, bytes: NSData(data: bytes))
  }

  /// Makes an image that keeps `bytes`, with 4 for each pixel, in memory for as long as it lives.
  static func make(width: Int, height: Int, bytes: NSData) throws -> CGImage {
    let provider = try #require(CGDataProvider(data: bytes))
    let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let image = unsafe CGImage(
      width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
      space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
      provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    return try #require(image)
  }

  /// Makes an image of one colour, with colours measured in `colorSpace`.
  static func make(
    width: Int, height: Int, filledWith color: CGColor, in colorSpace: CGColorSpace
  ) throws -> CGImage {
    let context = unsafe CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
      space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    let canvas = try #require(context)
    canvas.setFillColor(color)
    canvas.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return try #require(canvas.makeImage())
  }

  /// Makes a black image that is as opaque as each number in `alphas` says, from 0 to 255.
  static func make(alphas: [[UInt8]]) throws -> CGImage {
    let width = try #require(alphas.first).count
    let bytes = Data(alphas.joined().flatMap { [0, 0, 0, $0] })
    let provider = try #require(CGDataProvider(data: bytes as CFData))
    let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let image = unsafe CGImage(
      width: width, height: alphas.count, bitsPerComponent: 8, bitsPerPixel: 32,
      bytesPerRow: width * 4, space: colorSpace,
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
      provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    return try #require(image)
  }

  /// Reads a PNG or JPG back, as the app that opens it would.
  static func decode(_ data: Data) throws -> CGImage {
    let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
  }

  /// How opaque each pixel of `image` is, from 0 to 255, in rows from top to bottom.
  static func alphas(of image: CGImage) throws -> [[UInt8]] {
    let width = image.width
    let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = unsafe CGContext(
      data: nil, width: width, height: image.height, bitsPerComponent: 8, bytesPerRow: width * 4,
      space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    let canvas = try #require(context)
    canvas.draw(image, in: CGRect(x: 0, y: 0, width: width, height: image.height))
    let bytes = [UInt8](try #require(canvas.makeImage()?.dataProvider?.data as Data?))
    return (0..<image.height).map { row in
      (0..<width).map { bytes[(row * width + $0) * 4 + 3] }
    }
  }

  /// The pixels of `image`, from top to bottom, each row from left to right.
  static func rows(of image: CGImage) throws -> [[Pixel]] {
    let width = image.width
    let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = unsafe CGContext(
      data: nil, width: width, height: image.height, bitsPerComponent: 8, bytesPerRow: width * 4,
      space: colorSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    let canvas = try #require(context)
    canvas.draw(image, in: CGRect(x: 0, y: 0, width: width, height: image.height))
    let bytes = [UInt8](try #require(canvas.makeImage()?.dataProvider?.data as Data?))
    return (0..<image.height).map { row in
      (0..<width).map { column in
        let start = (row * width + column) * 4
        return Pixel(red: bytes[start], green: bytes[start + 1], blue: bytes[start + 2])
      }
    }
  }
}
