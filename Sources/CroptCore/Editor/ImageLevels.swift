import CoreGraphics
import Foundation

/// The image being edited, with smaller and smaller copies of it.
///
/// Drawing a tall image zoomed out would read every one of its pixels each time. The copies, each
/// half the size of the one before, make that fast. They add a third to the memory it takes.
struct ImageLevels: Sendable {
  /// The full image first.
  private let levels: [CGImage]

  /// The size of the full image, in pixels.
  let size: CGSize

  /// The full image.
  var full: CGImage { levels[0] }

  /// Smaller copies than this are not worth making.
  private static let smallestSide = 512

  /// How many pixels of one line `brightness` reads at most.
  private static let longestRead = 4096

  /// Unpacks `image` and makes the copies, away from the main thread. Returns `nil` when there is
  /// not enough memory.
  @concurrent
  init?(of image: CGImage) async {
    // An image read from a file is unpacked again for every drawing, unless it is redrawn once.
    guard let full = image.redrawn(width: image.width, height: image.height) else { return nil }
    var levels = [full]
    var last = full
    while max(last.width, last.height) > Self.smallestSide, min(last.width, last.height) > 1 {
      let half = last.redrawn(width: (last.width + 1) / 2, height: (last.height + 1) / 2)
      guard let half else { return nil }
      levels.append(half)
      last = half
    }
    self.levels = levels
    self.size = CGSize(width: full.width, height: full.height)
  }

  /// A surface of this size without anything on it, for the tools on the Board.
  init(blank size: CGSize) {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let dot = CGContext.canvas(
        width: 1, height: 1, in: space, layout: CGImageAlphaInfo.premultipliedLast.rawValue)?
        .makeImage()
    else { preconditionFailure("There is always memory for one pixel") }
    levels = [dot]
    self.size = size
  }

  /// Draws the pixels of the full image that are in `area`. `context` has one unit for each of
  /// them, with y growing downwards, and shows them at `zoom`.
  func draw(_ area: CGRect, in context: CGContext, zoom: CGFloat) {
    // The smallest copy that still has enough pixels.
    let index = zoom < 1 ? min(Int(log2(1 / zoom)), levels.count - 1) : 0
    let level = levels[index]
    let scale = CGSize(
      width: size.width / CGFloat(level.width), height: size.height / CGFloat(level.height))

    // Only the visible part. The extra pixels around it are for smoothing its edges.
    let part = CGRect(
      x: area.minX / scale.width, y: area.minY / scale.height,
      width: area.width / scale.width, height: area.height / scale.height
    )
    .insetBy(dx: -4, dy: -4).integral
    .intersection(CGRect(x: 0, y: 0, width: level.width, height: level.height))
    guard let image = level.cropping(to: part) else { return }
    context.drawUpright(
      image,
      in: CGRect(
        x: part.minX * scale.width, y: part.minY * scale.height,
        width: part.width * scale.width, height: part.height * scale.height))
  }

  /// How bright the image is, from 0 to 255, at evenly spaced places of some columns, or of rows
  /// when not `isVertical`. `side` is the part of those lines to look at. Gives one list for each
  /// line, or `nil` when macOS cannot draw them. The places are in no particular order.
  func brightness(
    of lines: Range<Int>, isVertical: Bool, along side: Range<CGFloat>, samples: Int
  ) -> [[UInt8]]? {
    let start = Int(max(0, side.lowerBound))
    let length = Int(min(side.upperBound, isVertical ? size.height : size.width)) - start
    let count = min(samples, length)
    guard count > 0, !lines.isEmpty,
      let space = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)
    else { return nil }
    let (width, height) = isVertical ? (lines.count, count) : (count, lines.count)
    guard
      let canvas = CGContext.canvas(
        width: width, height: height, in: space, layout: CGImageAlphaInfo.none.rawValue)
    else { return nil }
    canvas.setFillColor(CGColor(gray: 1, alpha: 1))
    canvas.fill(CGRect(x: 0, y: 0, width: width, height: height))
    canvas.interpolationQuality = .none
    // Core Graphics reads all of what it draws smaller. So of very long lines it gets only some
    // parts, spread over the whole length.
    let parts = length > Self.longestRead ? 32 : 1
    let partLength = min(length, Self.longestRead) / parts
    let partCount = count / parts
    for index in 0..<parts {
      let place = start + index * length / parts
      let area =
        isVertical
        ? CGRect(x: lines.lowerBound, y: place, width: lines.count, height: partLength)
        : CGRect(x: place, y: lines.lowerBound, width: partLength, height: lines.count)
      guard let part = levels[0].cropping(to: area) else { return nil }
      let target =
        isVertical
        ? CGRect(x: 0, y: index * partCount, width: width, height: partCount)
        : CGRect(x: index * partCount, y: 0, width: partCount, height: height)
      canvas.draw(part, in: target)
    }
    guard let image = canvas.makeImage(), let data = image.dataProvider?.data as Data? else {
      return nil
    }
    let bytes = [UInt8](data)
    let row = image.bytesPerRow
    guard bytes.count >= row * (height - 1) + width else { return nil }
    if isVertical {
      return (0..<width).map { x in (0..<height).map { bytes[$0 * row + x] } }
    }
    return (0..<height).map { Array(bytes[($0 * row)..<($0 * row + width)]) }
  }

  /// An empty drawing area in sRGB. It keeps the transparency of the image.
  func makeSmallCanvas(width: Int, height: Int) -> CGContext? {
    CGColorSpace(name: CGColorSpace.sRGB).flatMap {
      levels[0].makeCanvas(width: width, height: height, in: $0)
    }
  }

  /// An empty drawing area for `area`, with one unit for each pixel of the full image and y growing
  /// downwards. It keeps the colours and the transparency of the image.
  func makeContext(for area: CGRect) -> CGContext? {
    let context = levels[0].makeCanvas(width: Int(area.width), height: Int(area.height))
    context?.translateBy(x: 0, y: area.height)
    context?.scaleBy(x: 1, y: -1)
    context?.translateBy(x: -area.minX, y: -area.minY)
    return context
  }
}

extension CGContext {
  /// Draws `image` in a context whose y grows downwards, where `draw` alone would flip it.
  func drawUpright(_ image: CGImage, in area: CGRect) {
    saveGState()
    translateBy(x: area.minX, y: area.maxY)
    scaleBy(x: 1, y: -1)
    draw(image, in: CGRect(origin: .zero, size: area.size))
    restoreGState()
  }
}
