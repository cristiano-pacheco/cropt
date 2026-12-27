import CoreGraphics

/// What the pointer can take hold of while cropping.
public enum CropPart: Equatable, Sendable {
  /// A corner or the middle of an edge.
  case handle(BoxHandle)
  /// The crop itself, which moves as a whole.
  case inside
  /// Anywhere else. A drag from there makes a new crop.
  case outside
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
    let handle = BoxHandle.allCases.first {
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
