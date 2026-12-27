import CoreGraphics

/// Decides where a Pin appears and how large it can be. It always keeps the image's proportions.
///
/// Everything uses macOS screen coordinates, in points measured from the bottom left.
public struct PinLayout: Equatable, Sendable {
  private let sizeOnScreen: CGSize
  private let area: CGRect

  /// How far each new Pin moves away from one that is in its place.
  private static let step: CGFloat = 24
  /// The shorter side of the smallest Pin, so the user can still grab it.
  private static let shortestSide: CGFloat = 24

  /// Describes a Pin of an image that was `sizeOnScreen` large, on a display with `area` free.
  public init(sizeOnScreen: CGSize, in area: CGRect) {
    self.sizeOnScreen = sizeOnScreen
    self.area = area
  }

  /// The scale that fills the display.
  private var largestScale: CGFloat {
    min(area.width / sizeOnScreen.width, area.height / sizeOnScreen.height)
  }

  private var firstScale: CGFloat { min(1, largestScale) }

  private var smallestScale: CGFloat {
    min(firstScale, Self.shortestSide / min(sizeOnScreen.width, sizeOnScreen.height))
  }

  private func size(at scale: CGFloat) -> CGSize {
    CGSize(width: sizeOnScreen.width * scale, height: sizeOnScreen.height * scale)
  }

  /// Where a new Pin appears: in the middle, or beside the middle when another Pin is there.
  public func firstFrame(avoiding others: [CGRect]) -> CGRect {
    let size = size(at: firstScale)
    // Whole points keep the image sharp.
    let middle = CGRect(
      x: (area.midX - size.width / 2).rounded(.down),
      y: (area.midY - size.height / 2).rounded(.down),
      width: size.width, height: size.height)

    let isFree = { (frame: CGRect) in !others.contains { isSamePlace($0, frame) } }
    // First down to the right, then up to the left, while there is room.
    for direction in [Self.step, -Self.step] {
      var frame = middle
      while area.contains(frame) {
        if isFree(frame) { return frame }
        frame = frame.offsetBy(dx: direction, dy: -direction)
      }
    }
    // A Pin as large as the display has no room, so part of it goes over the edge.
    var frame = middle
    while area.contains(CGPoint(x: frame.minX, y: frame.maxY - 1)) {
      if isFree(frame) { return frame }
      frame = frame.offsetBy(dx: Self.step, dy: -Self.step)
    }
    return middle
  }

  /// Whether the top left corners are so close that one Pin would look like part of the other.
  private func isSamePlace(_ first: CGRect, _ second: CGRect) -> Bool {
    abs(first.minX - second.minX) < Self.step / 2 && abs(first.maxY - second.maxY) < Self.step / 2
  }

  /// The new frame when the user drags `handle` of a Pin that was at `start`.
  ///
  /// `offset` is how far the pointer is from where the drag began. The opposite corner or edge stays
  /// in place.
  public func frame(dragging handle: PinHandle, of start: CGRect, by offset: CGVector) -> CGRect {
    // How much the pointer asks to grow each side. An edge ignores the other direction.
    let growth = CGSize(
      width: offset.dx * handle.horizontal, height: offset.dy * handle.vertical)
    let sides = CGSize(
      width: start.width * abs(handle.horizontal), height: start.height * abs(handle.vertical))
    // The point nearest to the pointer on the diagonal, where the proportions are right. For
    // example, a corner of a 200x100 Pin dragged by (100, 50) gives 0.5: half as large again.
    let change =
      (growth.width * sides.width + growth.height * sides.height)
      / (sides.width * sides.width + sides.height * sides.height)

    let wanted = start.width / sizeOnScreen.width * (1 + change)
    let size = size(at: min(max(wanted, smallestScale), largestScale))
    return CGRect(
      x: start.midX - size.width / 2 + handle.horizontal * (size.width - start.width) / 2,
      y: start.midY - size.height / 2 + handle.vertical * (size.height - start.height) / 2,
      width: size.width, height: size.height)
  }
}

/// A part of a Pin's edge that resizes it.
public enum PinHandle: CaseIterable, Sendable {
  case topLeft, top, topRight, left, right, bottomLeft, bottom, bottomRight

  /// How close to an edge the pointer has to be, in points.
  private static let reach: CGFloat = 8

  /// Finds the handle at `point`, measured from the bottom left of a Pin of `size`. Returns `nil`
  /// inside, where the user moves the Pin.
  public init?(at point: CGPoint, in size: CGSize) {
    func side(_ position: CGFloat, _ length: CGFloat) -> CGFloat {
      // A tiny Pin keeps half of its length for moving.
      let nearby = min(Self.reach, length / 4)
      if position < nearby { return -1 }
      if position > length - nearby { return 1 }
      return 0
    }
    let horizontal = side(point.x, size.width)
    let vertical = side(point.y, size.height)
    let match = Self.allCases.first {
      $0.horizontal == horizontal && $0.vertical == vertical
    }
    guard let match else { return nil }
    self = match
  }

  /// -1 on the left, 1 on the right, 0 in between.
  var horizontal: CGFloat {
    switch self {
    case .topLeft, .left, .bottomLeft: -1
    case .top, .bottom: 0
    case .topRight, .right, .bottomRight: 1
    }
  }

  /// -1 at the bottom, 1 at the top, 0 in between.
  var vertical: CGFloat {
    switch self {
    case .bottomLeft, .bottom, .bottomRight: -1
    case .left, .right: 0
    case .topLeft, .top, .topRight: 1
    }
  }
}
