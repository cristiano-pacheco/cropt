import CoreGraphics

/// Which part of its image a Pin shows. Only an image taller than the display has more to show than
/// fits. All of it is measured from the top left.
public struct PinScroll: Equatable, Sendable {
  /// Where the visible part starts, as a multiple of the width of the image. So it stays at the same
  /// place when the Pin is resized.
  private var top: CGFloat = 0

  /// Starts at the top.
  public init() {}

  /// The part of an image of size `image` that a window of size `window` shows, in the same unit as
  /// `image`. The width of the image fills the window.
  public func visiblePart(of image: CGSize, in window: CGSize) -> CGRect {
    let height = window.height * image.width / window.width
    // Less than one pixel is only rounding.
    guard height + 1 < image.height else { return CGRect(origin: .zero, size: image) }
    return CGRect(
      x: 0, y: min(top * image.width, image.height - height), width: image.width, height: height)
  }

  /// Scrolls down by `distance`, in the unit of `window`, or up when it is negative.
  public mutating func move(by distance: CGFloat, over image: CGSize, in window: CGSize) {
    let part = visiblePart(of: image, in: window)
    let wanted = part.minY + distance * image.width / window.width
    top = min(max(wanted, 0), image.height - part.height) / image.width
  }
}
