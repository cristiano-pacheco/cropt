import CoreGraphics

/// The image being edited, with smaller and smaller copies of it.
///
/// Drawing a tall image zoomed out would read every one of its pixels each time. The copies, each
/// half the size of the one before, make that fast. They add a third to the memory it takes.
struct ImageLevels: Sendable {
  /// The full image first.
  private let levels: [CGImage]

  /// The size of the full image, in pixels.
  let size: CGSize

  /// Smaller copies than this are not worth making.
  private static let smallestSide = 512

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
