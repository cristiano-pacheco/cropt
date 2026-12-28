import CoreGraphics

/// The eight places from which a box, such as the crop, can be resized.
public enum BoxHandle: CaseIterable, Equatable, Sendable {
  /// The corners, clockwise.
  case topLeft, topRight, bottomRight, bottomLeft
  /// The middle of each edge, clockwise.
  case top, right, bottom, left

  /// Which vertical edge moves: -1 is the left one, 1 is the right one and 0 is neither.
  var horizontal: CGFloat {
    switch self {
    case .topLeft, .left, .bottomLeft: -1
    case .topRight, .right, .bottomRight: 1
    case .top, .bottom: 0
    }
  }

  /// Which horizontal edge moves: -1 is the top one, 1 is the bottom one and 0 is neither.
  var vertical: CGFloat {
    switch self {
    case .topLeft, .top, .topRight: -1
    case .bottomLeft, .bottom, .bottomRight: 1
    case .left, .right: 0
    }
  }

  /// Where the handle is on `box`.
  public func position(on box: CGRect) -> CGPoint {
    CGPoint(
      x: box.midX + horizontal * box.width / 2, y: box.midY + vertical * box.height / 2)
  }

  /// Resizes `box` so that this handle is at `point`. What is opposite stays where it is. The
  /// result covers whole pixels and has at least one, also when the pointer crosses to the other
  /// side.
  func resizing(_ box: CGRect, to point: CGPoint) -> CGRect {
    func side(_ direction: CGFloat, _ low: CGFloat, _ high: CGFloat, _ pointer: CGFloat)
      -> (start: CGFloat, length: CGFloat)
    {
      guard direction != 0 else { return (low, high - low) }
      let anchor = direction > 0 ? low : high
      let end = pointer.rounded()
      return (min(anchor, end), max(1, abs(end - anchor)))
    }
    let x = side(horizontal, box.minX, box.maxX, point.x)
    let y = side(vertical, box.minY, box.maxY, point.y)
    return CGRect(x: x.start, y: y.start, width: x.length, height: y.length)
  }

  /// The same, but the width is always `ratio` times the height. From an edge, the box grows on both
  /// sides of the other direction. With an `area`, a corner stays inside it.
  func resizing(_ box: CGRect, to point: CGPoint, ratio: CGFloat, within area: CGRect?) -> CGRect {
    let free = resizing(box, to: point)
    var (width, height) = (free.width, free.height)
    // The longer way of the pointer decides, so the box always reaches it.
    if vertical == 0 || (horizontal != 0 && width > height * ratio) {
      height = width / ratio
    } else {
      width = height * ratio
    }
    let anchor = CGPoint(
      x: horizontal > 0 ? box.minX : box.maxX, y: vertical > 0 ? box.minY : box.maxY)
    let (goesRight, goesDown) = (point.x >= anchor.x, point.y >= anchor.y)
    if let area {
      let across = goesRight ? area.maxX - anchor.x : anchor.x - area.minX
      let down = goesDown ? area.maxY - anchor.y : anchor.y - area.minY
      let part = min(1, across / width, down / height)
      (width, height) = (width * part, height * part)
    }
    (width, height) = (max(1, width.rounded()), max(1, height.rounded()))
    let x = goesRight ? anchor.x : anchor.x - width
    let y = goesDown ? anchor.y : anchor.y - height
    return CGRect(
      x: horizontal == 0 ? (box.midX - width / 2).rounded() : x,
      y: vertical == 0 ? (box.midY - height / 2).rounded() : y, width: width, height: height)
  }
}
