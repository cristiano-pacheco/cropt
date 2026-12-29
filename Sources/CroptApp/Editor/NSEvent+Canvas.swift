import AppKit

/// How far the keys and the wheel go, the same in the Editor and on the Board.
extension NSEvent {
  /// How far an arrow key moves something, further with ⇧. In pixels of the image that is edited or
  /// cropped, or in points of the Board.
  var arrowStep: CGFloat { modifierFlags.contains(.shift) ? 10 : 1 }

  /// By how much the wheel changes the zoom with ⌘. A mouse without precise steps counts lines.
  var wheelZoom: CGFloat { exp(scrollingDeltaY * (hasPreciseScrollingDeltas ? 0.005 : 0.1)) }
}
