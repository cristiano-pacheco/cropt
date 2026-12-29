import CoreGraphics

/// Draws the Export of the Board from its `BoardScene`.
struct BoardRenderer: Sendable {
  /// The Export needs 4 bytes for each pixel, more than once, and few apps can paste a larger image.
  private static let mostPixels: CGFloat = 80_000_000
  /// A JPG cannot be longer.
  private static let longestSide: CGFloat = 65_535

  let scene: BoardScene

  private var scale: CGFloat { scene.pixelsPerPoint }

  /// The size of the Export in pixels.
  private var size: CGSize {
    CGSize(
      width: (scene.page.width * scale).rounded(), height: (scene.page.height * scale).rounded())
  }

  /// Whether the Export can be made at its full size.
  var fits: Bool {
    size.width * size.height <= Self.mostPixels && max(size.width, size.height) <= Self.longestSide
  }

  /// The flat image, or `nil` when there is nothing to show or no memory for it.
  func flatImage() -> CGImage? {
    guard !scene.pictures.isEmpty, fits, let colorSpace,
      let context = CGContext.canvas(
        width: Int(size.width), height: Int(size.height), in: colorSpace,
        layout: (scene.background.color == nil
          ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast).rawValue)
    else { return nil }
    if let color = scene.background.color {
      context.setFillColor(color)
      context.fill(CGRect(origin: .zero, size: size))
    }
    // From here on y grows downwards, as on the Board.
    context.translateBy(x: 0, y: size.height)
    context.scaleBy(x: 1, y: -1)
    for picture in scene.pictures {
      guard draw(picture, in: context) else { return nil }
    }
    // On the same whole pixels as the images they belong to.
    let frames = Dictionary(
      uniqueKeysWithValues: scene.pictures.map { ($0.id, onBoard(pixels(of: $0.frame))) })
    for overlay in scene.overlays {
      let placed = scene.place(overlay, seenAt: frames)
      context.saveGState()
      context.scaleBy(x: scale, y: scale)
      context.translateBy(x: -scene.page.minX, y: -scene.page.minY)
      context.concatenate(placed.toBoard)
      placed.draw(in: context)
      context.restoreGState()
    }
    return context.makeImage()
  }

  /// Undoes `pixels(of:)`.
  private func onBoard(_ pixels: CGRect) -> CGRect {
    CGRect(
      x: pixels.minX / scale + scene.page.minX, y: pixels.minY / scale + scene.page.minY,
      width: pixels.width / scale, height: pixels.height / scale)
  }

  /// Returns `false` when there is not enough memory.
  private func draw(_ picture: BoardScene.Picture, in context: CGContext) -> Bool {
    let area = pixels(of: picture.frame)
    let sheetRadius = picture.sheetRadius * scale
    let sheet = unsafe CGPath(
      roundedRect: area, cornerWidth: sheetRadius, cornerHeight: sheetRadius, transform: nil)
    let shadow = BoardScene.shadow

    context.saveGState()
    // Shadows ignore the scale of the context, and for them y grows upwards.
    context.setShadow(
      offset: CGSize(width: 0, height: -shadow.y * scale), blur: shadow.blur * scale,
      color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: shadow.opacity))
    context.setFillColor(BoardScene.paper)
    context.addPath(sheet)
    context.fillPath()
    context.restoreGState()

    return picture.image.draw(
      in: area, cornerRadius: picture.cornerRadius * scale, on: context)
  }

  /// `frame` in the pixels of the Export, measured from its top. On whole pixels, so an image that
  /// keeps its size also keeps every pixel.
  private func pixels(of frame: CGRect) -> CGRect {
    let width = max(1, (frame.width * scale).rounded())
    let height = max(1, (frame.height * scale).rounded())
    return CGRect(
      x: ((frame.minX - scene.page.minX) * scale).rounded(),
      y: ((frame.minY - scene.page.minY) * scale).rounded(), width: width, height: height)
  }

  /// The colours that all images have, so none changes. Different ones fit in Display P3.
  private var colorSpace: CGColorSpace? {
    let spaces = scene.pictures.map(\.flat.colorSpace)
    if let first = spaces.first, let shared = first, spaces.allSatisfy({ $0 == shared }),
      shared.model == .rgb, shared.supportsOutput
    {
      return shared
    }
    return CGColorSpace(name: CGColorSpace.displayP3)
  }
}
