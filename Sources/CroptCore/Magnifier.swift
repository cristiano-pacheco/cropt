import CoreGraphics

/// Enlarges the pixels around the pointer, so the user can start and end on the right one.
public struct Magnifier: Sendable {
  /// An even number, so the corner where the area starts or ends is in the middle.
  private static let pixelsAcross = 16
  /// How large each pixel of the display looks, in points.
  private static let pointsPerPixel: CGFloat = 8
  /// Between the pointer and the magnifier, in points. The dimensions of the area fit in it.
  private static let gap: CGFloat = 32

  private let display: Display

  /// Describes the magnifier of one display.
  public init(on display: Display) {
    self.display = display
  }

  /// The pixels around `corner`, one for each real pixel, to be drawn enlarged without smoothing.
  /// Whatever is past the edge of the display is grey.
  ///
  /// `corner` comes from `Display.pixelCorner(closestTo:)`, and `displayImage` shows the whole
  /// display.
  public func image(around corner: CGPoint, in displayImage: CGImage) -> CGImage? {
    let across = Self.pixelsAcross
    // The image decides the scale, as it does for the Capture.
    let scale = CGFloat(displayImage.width) / display.size.width
    let left = Int((corner.x * scale).rounded()) - across / 2
    let top = Int((corner.y * scale).rounded()) - across / 2
    let wanted = CGRect(x: left, y: top, width: across, height: across)
    let visible = wanted.intersection(
      CGRect(x: 0, y: 0, width: displayImage.width, height: displayImage.height))

    // The colours of the display itself, or converting them could change the pixels.
    let colorSpace = displayImage.colorSpace.flatMap { $0.model == .rgb ? $0 : nil }
    guard
      let canvas = unsafe CGContext(
        data: nil, width: across, height: across, bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace ?? CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { return nil }
    canvas.setFillColor(red: 0.85, green: 0.85, blue: 0.85, alpha: 1)
    canvas.fill(CGRect(x: 0, y: 0, width: across, height: across))
    if !visible.isEmpty, let pixels = displayImage.cropping(to: visible) {
      canvas.interpolationQuality = .none
      // A canvas measures from the bottom, and `visible` from the top.
      canvas.draw(
        pixels,
        in: CGRect(
          x: visible.minX - wanted.minX, y: wanted.maxY - visible.maxY,
          width: visible.width, height: visible.height))
    }
    return canvas.makeImage()
  }

  /// Where the magnifier goes, in points from the top left corner of the display.
  ///
  /// It stays beside the pointer and on the display. While the user drags `area`, it is outside the
  /// area when there is room.
  public func frame(at pointer: CGPoint, selecting area: CGRect?) -> CGRect {
    let side = CGFloat(Self.pixelsAcross) * Self.pointsPerPixel
    // Right and below, unless the pointer is dragging the left or the top edge.
    let goesLeft = area.map { pointer.x <= $0.minX } ?? false
    let goesUp = area.map { pointer.y <= $0.minY } ?? false
    return CGRect(
      x: Self.start(
        beside: pointer.x, side: side, before: goesLeft, along: display.size.width),
      y: Self.start(
        beside: pointer.y, side: side, before: goesUp, along: display.size.height),
      width: side, height: side)
  }

  /// Changes to the other side of the pointer when the wanted one has no room.
  private static func start(
    beside pointer: CGFloat, side: CGFloat, before: Bool, along length: CGFloat
  ) -> CGFloat {
    let first = pointer - gap - side
    let second = pointer + gap
    if before { return first >= 0 ? first : second }
    return second + side <= length ? second : first
  }
}
