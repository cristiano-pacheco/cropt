import CoreGraphics

/// Turns the pointer positions of one drag into an area.
///
/// The area always covers whole pixels and never leaves the display where the drag started.
public struct AreaDrag: Equatable, Sendable {
  private let display: Display
  private let start: CGPoint
  private var current: CGPoint

  /// Starts a drag at `start`, in points from the top left corner of `display`.
  public init(on display: Display, from start: CGPoint) {
    self.display = display
    self.start = display.pixelCorner(closestTo: start)
    self.current = self.start
  }

  /// Follows the pointer to `point`, in points from the top left corner of the display.
  public mutating func move(to point: CGPoint) {
    current = display.pixelCorner(closestTo: point)
  }

  /// The area dragged so far, or `nil` while it has no width or no height.
  public var selection: AreaSelection? {
    guard current.x != start.x, current.y != start.y else { return nil }
    let rect = CGRect(
      x: min(start.x, current.x), y: min(start.y, current.y),
      width: abs(current.x - start.x), height: abs(current.y - start.y))
    return AreaSelection(display: display, rect: rect)
  }
}

extension Display {
  /// The corner between pixels where an area starts or ends when the pointer is at `point`. Both
  /// are in points from the top left corner of the display.
  public func pixelCorner(closestTo point: CGPoint) -> CGPoint {
    CGPoint(
      x: closestPixelEdge(to: point.x, along: size.width),
      y: closestPixelEdge(to: point.y, along: size.height))
  }

  private func closestPixelEdge(to position: CGFloat, along length: CGFloat) -> CGFloat {
    // macOS can stop the pointer one point before the right and bottom edges. That last point
    // counts as the edge, or the last pixels of the display could never be selected.
    guard position < length - 1 else { return length }
    return max(0, (position * scale).rounded() / scale)
  }
}
