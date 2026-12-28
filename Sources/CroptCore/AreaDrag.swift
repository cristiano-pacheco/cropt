import CoreGraphics

/// Turns the pointer positions of one drag into an area.
///
/// The area always covers whole pixels and never leaves the display where the drag started.
public struct AreaDrag: Equatable, Sendable {
  private let display: Display
  /// The corner that stays where it is.
  private var start: CGPoint
  /// The corner that follows the pointer.
  private var end: CGPoint
  private var pointer: CGPoint

  /// Whether the area is a square, as while the user holds ⇧.
  public var keepsSquare = false
  /// Whether the pointer moves the whole area instead of its corner, as while the user holds Space.
  public var movesArea = false {
    willSet {
      // What moves is what the user sees, and that can be a square.
      if newValue, !movesArea { end = visibleEnd }
    }
  }

  /// Starts a drag at `start`, in points from the top left corner of `display`.
  public init(on display: Display, from start: CGPoint) {
    self.display = display
    self.start = display.pixelCorner(closestTo: start)
    end = self.start
    pointer = self.start
  }

  /// Follows the pointer to `point`, in points from the top left corner of the display.
  public mutating func move(to point: CGPoint) {
    let last = pointer
    pointer = display.pixelCorner(closestTo: point)
    guard movesArea else {
      // Also after a move that the edge of the display stopped, when the corner is not at the
      // pointer: only so can the user still reach every size.
      end = pointer
      return
    }
    let dx = Self.limited(pointer.x - last.x, start.x, end.x, to: display.size.width)
    let dy = Self.limited(pointer.y - last.y, start.y, end.y, to: display.size.height)
    start = CGPoint(x: start.x + dx, y: start.y + dy)
    end = CGPoint(x: end.x + dx, y: end.y + dy)
  }

  /// The area dragged so far, or `nil` while it has no width or no height.
  public var selection: AreaSelection? {
    let end = visibleEnd
    guard end.x != start.x, end.y != start.y else { return nil }
    let rect = CGRect(
      x: min(start.x, end.x), y: min(start.y, end.y),
      width: abs(end.x - start.x), height: abs(end.y - start.y))
    return AreaSelection(display: display, rect: rect)
  }

  /// Where the moving corner is. For a square the longer side decides, as far as the display goes.
  private var visibleEnd: CGPoint {
    guard keepsSquare, !movesArea else { return end }
    let (width, height) = (end.x - start.x, end.y - start.y)
    let side = min(
      max(abs(width), abs(height)),
      width < 0 ? start.x : display.size.width - start.x,
      height < 0 ? start.y : display.size.height - start.y)
    return CGPoint(
      x: start.x + (width < 0 ? -side : side), y: start.y + (height < 0 ? -side : side))
  }

  /// How far both corners can move in one direction without leaving the display.
  private static func limited(
    _ distance: CGFloat, _ one: CGFloat, _ other: CGFloat, to length: CGFloat
  ) -> CGFloat {
    min(max(distance, -min(one, other)), length - max(one, other))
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
