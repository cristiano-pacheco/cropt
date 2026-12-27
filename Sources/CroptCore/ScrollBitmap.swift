import CoreGraphics
import Foundation

/// The pixel memory of a Scrolling Capture: drawing into it, copying it and making images of it.
///
/// Core Graphics works on raw memory, so every `unsafe` call for a Scrolling Capture is here.
enum ScrollBitmap {
  static let bytesPerPixel = 4

  /// The layout of the pixels: the one macOS uses for the screen, so copying is fast.
  private static let layout = CGBitmapInfo(
    rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)

  /// Copies the pixels of `image` into rows of `tilesPerRow` tiles. Pixels past the right edge are
  /// 0. Returns `nil` when macOS cannot draw the image.
  static func tiles(
    of image: CGImage, tilesPerRow: Int, colorSpace: CGColorSpace
  ) -> [PackedBytes]? {
    var tiles = [PackedBytes](repeating: .zero, count: tilesPerRow * image.height)
    // The canvas writes straight into `tiles`, and does not outlive this closure.
    let isDrawn = unsafe tiles.withUnsafeMutableBytes { bytes in
      guard
        let canvas = unsafe CGContext(
          data: bytes.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
          bytesPerRow: tilesPerRow * PackedBytes.byteCount, space: colorSpace,
          bitmapInfo: layout.rawValue)
      else { return false }
      canvas.setBlendMode(.copy)
      canvas.interpolationQuality = .none
      canvas.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
      return true
    }
    return isDrawn ? tiles : nil
  }

  /// Adds the bytes of some tiles to the end of `data`.
  static func append(_ tiles: ArraySlice<PackedBytes>, to data: inout Data) {
    unsafe tiles.withUnsafeBytes { unsafe data.append(contentsOf: $0) }
  }

  /// Reads `count` tiles, starting at tile number `first`.
  static func tiles(in data: Data, from first: Int, count: Int) -> [PackedBytes] {
    precondition(first >= 0 && (first + count) * PackedBytes.byteCount <= data.count)
    return unsafe data.withUnsafeBytes { bytes in
      (first..<(first + count)).map {
        unsafe bytes.loadUnaligned(
          fromByteOffset: $0 * PackedBytes.byteCount, as: PackedBytes.self)
      }
    }
  }

  /// Makes an image that shares the memory of `data`. Changing `data` while the image exists copies
  /// all of it.
  static func image(
    of data: Data, width: Int, height: Int, bytesPerRow: Int, colorSpace: CGColorSpace
  ) -> CGImage? {
    guard let provider = CGDataProvider(data: data as CFData) else { return nil }
    return unsafe CGImage(
      width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8 * bytesPerPixel,
      bytesPerRow: bytesPerRow, space: colorSpace, bitmapInfo: layout, provider: provider,
      decode: nil, shouldInterpolate: false, intent: .defaultIntent)
  }

  /// Draws a copy of `image` with another size.
  static func resized(
    _ image: CGImage, width: Int, height: Int, colorSpace: CGColorSpace
  ) -> CGImage? {
    let canvas = unsafe CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
      space: colorSpace, bitmapInfo: layout.rawValue)
    canvas?.interpolationQuality = .low
    canvas?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return canvas?.makeImage()
  }
}
