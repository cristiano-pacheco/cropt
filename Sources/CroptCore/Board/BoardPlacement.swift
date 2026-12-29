import CoreGraphics

/// Decides where images go when they arrive. Nothing else places them.
enum BoardPlacement {
  /// The space between two images, in points.
  static let gap: CGFloat = 24

  /// Gives `new` their places, from left to right after `present`, along the top of the last one.
  static func place(_ new: [BoardImage], after present: [BoardImage]) -> [BoardImage] {
    let last = present.max { $0.frame.maxX < $1.frame.maxX }
    var next = last.map { CGPoint(x: $0.frame.maxX + gap, y: $0.frame.minY) } ?? .zero
    return new.map { image in
      var image = image
      image.frame.origin = next
      next.x = image.frame.maxX + gap
      return image
    }
  }
}
