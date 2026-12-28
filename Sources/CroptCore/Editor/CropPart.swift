import CoreGraphics

/// What the pointer can take hold of while cropping.
public enum CropPart: Equatable, Sendable {
  /// A corner or an edge.
  case handle(BoxHandle)
  /// The crop itself, which moves as a whole.
  case inside
  /// Anywhere else. A drag from there makes a new crop.
  case outside
}

extension CropPart {
  /// What is at `point`. `length` is one point on screen, in pixels of the image.
  ///
  /// The whole length of an edge can be dragged, not only its middle. While the crop is untouched
  /// its edges are taken from outside only: inside, the user is drawing the first crop.
  init(at point: CGPoint, of crop: CGRect, isUntouched: Bool, point length: CGFloat) {
    let outside = (isUntouched ? 20 : 14) * length
    let inside = (isUntouched ? 0 : 8) * length
    let x = Axis(point.x, crop.minX, crop.maxX, outside: outside, inside: inside, point: length)
    let y = Axis(point.y, crop.minY, crop.maxY, outside: outside, inside: inside, point: length)
    guard x.isNear, y.isNear else {
      self = .outside
      return
    }
    // A corner reaches along both of its edges, as far as its mark on screen does.
    let horizontal = x.edge == 0 && y.edge != 0 ? x.corner : x.edge
    let vertical = y.edge == 0 && x.edge != 0 ? y.corner : y.edge
    let handle = BoxHandle.allCases.first {
      $0.horizontal == horizontal && $0.vertical == vertical
    }
    self = handle.map(CropPart.handle) ?? (isUntouched ? .outside : .inside)
  }

  /// How long the mark of a corner is on a side of `length`. `point` is one point on screen in the
  /// same unit.
  public static func cornerLength(on length: CGFloat, point: CGFloat = 1) -> CGFloat {
    length < 48 * point ? length / 3 : 22 * point
  }

  /// Where the pointer is in one direction. -1 is the low edge, 1 the high one, 0 neither.
  private struct Axis {
    /// Whether it is on the crop or close enough to it.
    let isNear: Bool
    /// The edge it takes hold of.
    let edge: CGFloat
    /// The corner whose mark it is beside.
    let corner: CGFloat

    init(
      _ value: CGFloat, _ low: CGFloat, _ high: CGFloat, outside: CGFloat, inside: CGFloat,
      point: CGFloat
    ) {
      isNear = value >= low - outside && value <= high + outside
      let nearest: CGFloat = value - low < high - value ? -1 : 1
      // How far inside the nearest edge the pointer is. Outside it is less than 0.
      let depth = min(value - low, high - value)
      edge = depth <= min(inside, (high - low) / 4) ? nearest : 0
      corner = depth <= CropPart.cornerLength(on: high - low, point: point) ? nearest : 0
    }
  }
}
