import CoreGraphics

/// A display the user can capture.
public struct Display: Equatable, Identifiable, Sendable {
  /// The number macOS gives the display.
  public let id: UInt32
  /// The size in points, the unit macOS uses to lay out windows.
  public let size: CGSize
  /// How many pixels fit in one point: 1 on a standard display, 2 on a Retina display.
  public let scale: CGFloat

  /// Describes a display.
  public init(id: UInt32, size: CGSize, scale: CGFloat) {
    self.id = id
    self.size = size
    self.scale = scale
  }
}
