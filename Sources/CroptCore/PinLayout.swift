import CoreGraphics

/// Decides where a Pin appears and how large it can be.
///
/// A Pin has the proportions of its image. Only an image taller than the display, such as a
/// Scrolling Capture, can be larger than the display. The Pin then shows a part of it, and
/// `PinScroll` decides which.
///
/// Everything uses macOS screen coordinates, in points measured from the bottom left.
public struct PinLayout: Equatable, Sendable {
  private let sizeOnScreen: CGSize
  private let area: CGRect

  /// How far each new Pin moves away from one that is in its place.
  private static let step: CGFloat = 24
  /// The shorter side of the smallest Pin, so the user can still grab it.
  private static let shortestSide: CGFloat = 24
  /// A Pin smaller than this has no room for its buttons and something to grab.
  private static let smallestWithButtons = CGSize(width: 112, height: 50)
  /// A tall image is shown whole when that makes it only a little smaller. Below this scale its
  /// text would be hard to read.
  private static let smallestLegibleScale: CGFloat = 0.8

  /// Whether a Pin of `size` shows its buttons.
  public static func hasRoomForButtons(_ size: CGSize) -> Bool {
    size.width >= smallestWithButtons.width && size.height >= smallestWithButtons.height
  }

  /// Describes a Pin of an image that was `sizeOnScreen` large, on a display with `area` free.
  public init(sizeOnScreen: CGSize, in area: CGRect) {
    self.sizeOnScreen = sizeOnScreen
    self.area = area
  }

  /// Whether the image is taller than the display at its own size.
  private var isTall: Bool { sizeOnScreen.height > area.height }

  /// The scale at which the whole image fills the display.
  private var wholeScale: CGFloat {
    min(area.width / sizeOnScreen.width, area.height / sizeOnScreen.height)
  }

  private var largestScale: CGFloat {
    isTall ? area.width / sizeOnScreen.width : wholeScale
  }

  private var firstScale: CGFloat {
    guard isTall else { return min(1, wholeScale) }
    let scale = wholeScale >= Self.smallestLegibleScale ? wholeScale : min(1, largestScale)
    return max(scale, smallestScale)
  }

  private var smallestScale: CGFloat {
    // A tall image has room to be wider, so its Pin always keeps the buttons.
    if isTall { return Self.smallestWithButtons.width / sizeOnScreen.width }
    return min(
      min(1, wholeScale), Self.shortestSide / min(sizeOnScreen.width, sizeOnScreen.height))
  }

  /// The size of the Pin with the image at `scale`, showing as much of it as the display can.
  private func size(at scale: CGFloat) -> CGSize {
    let height = sizeOnScreen.height * scale
    return CGSize(
      width: sizeOnScreen.width * scale, height: isTall ? min(height, area.height) : height)
  }

  /// Where a new Pin appears: in the middle, or beside the middle when another Pin is there.
  public func firstFrame(avoiding others: [CGRect]) -> CGRect {
    frame(of: size(at: firstScale), avoiding: others)
  }

  /// Where a Pin of `size` goes when its display was unplugged. It keeps its size when it fits.
  public func firstFrame(keeping size: CGSize, avoiding others: [CGRect]) -> CGRect {
    let scale = min(size.width / sizeOnScreen.width, largestScale)
    var fitting = self.size(at: scale)
    if isTall { fitting.height = min(fitting.height, size.height) }
    return frame(of: fitting, avoiding: others)
  }

  private func frame(of size: CGSize, avoiding others: [CGRect]) -> CGRect {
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
  /// `offset` is how far the pointer is from where the drag began. The opposite corner or edge
  /// stays in place. When a Pin shows only a part of a tall image, its top and bottom edges change
  /// how much of it shows.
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
    let scale = min(max(wanted, smallestScale), largestScale)
    var size = size(at: scale)
    if showsPart(start) {
      let change =
        handle.horizontal == 0
        ? CGSize(width: 0, height: growth.height)
        // The Pin keeps its shape, as every other Pin does.
        : CGSize(
          width: size.width - start.width,
          height: start.height * (size.width / start.width - 1))
      size = resized(start.size, by: change)
    }
    return CGRect(
      x: start.midX - size.width / 2 + handle.horizontal * (size.width - start.width) / 2,
      y: start.midY - size.height / 2 + handle.vertical * (size.height - start.height) / 2,
      width: size.width, height: size.height)
  }

  private func showsPart(_ frame: CGRect) -> Bool {
    // Less than a point is only rounding.
    isTall && frame.height + 1 < sizeOnScreen.height * frame.width / sizeOnScreen.width
  }

  /// Changes the size of a Pin that shows only a part of its image.
  private func resized(_ size: CGSize, by change: CGSize) -> CGSize {
    let width = size.width + change.width
    let most = self.size(at: width / sizeOnScreen.width).height
    let height = max(size.height + change.height, Self.smallestWithButtons.height)
    return CGSize(width: width, height: min(height, most))
  }
}

/// A part of a Pin's edge that resizes it.
public enum PinHandle: CaseIterable, Sendable {
  /// The four corners and the middle of the four edges, row by row.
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
