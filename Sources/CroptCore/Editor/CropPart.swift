import CoreGraphics

/// What the pointer can take hold of while cropping.
public enum CropPart: Equatable, Sendable {
  /// A corner or the middle of an edge.
  case handle(CropHandle)
  /// The crop itself, which moves as a whole.
  case inside
  /// Anywhere else. A drag from there makes a new crop.
  case outside
}

/// The eight places from which a crop can be resized.
public enum CropHandle: CaseIterable, Equatable, Sendable {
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

  /// Where the handle is on `crop`.
  public func position(on crop: CGRect) -> CGPoint {
    CGPoint(
      x: crop.midX + horizontal * crop.width / 2, y: crop.midY + vertical * crop.height / 2)
  }
}

extension CropPart {
  /// What is at `point`. The whole length of an edge can be dragged, not only its middle.
  init(at point: CGPoint, of crop: CGRect, tolerance: CGFloat) {
    guard crop.insetBy(dx: -tolerance, dy: -tolerance).contains(point) else {
      self = .outside
      return
    }
    // On a tiny crop, both edges can be close enough. The nearest one wins.
    let horizontal = Self.edge(near: point.x, crop.minX, crop.maxX, tolerance: tolerance)
    let vertical = Self.edge(near: point.y, crop.minY, crop.maxY, tolerance: tolerance)
    let handle = CropHandle.allCases.first {
      $0.horizontal == horizontal && $0.vertical == vertical
    }
    self = handle.map(CropPart.handle) ?? .inside
  }

  private static func edge(
    near value: CGFloat, _ low: CGFloat, _ high: CGFloat, tolerance: CGFloat
  ) -> CGFloat {
    let toLow = abs(value - low)
    let toHigh = abs(value - high)
    guard min(toLow, toHigh) <= tolerance else { return 0 }
    return toLow < toHigh ? -1 : 1
  }
}
