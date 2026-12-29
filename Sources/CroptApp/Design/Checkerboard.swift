import AppKit

/// The squares that stand for "transparent". They are only on screen, never in an Export.
@MainActor
enum Checkerboard {
  /// The smallest piece that repeats: two by two squares, each `square` points wide.
  static func tile(square: CGFloat) -> NSImage {
    NSImage(size: CGSize(width: 2 * square, height: 2 * square), flipped: false) { area in
      DesignColor.surface.nsColor.setFill()
      area.fill()
      DesignColor.checker.nsColor.setFill()
      CGRect(x: 0, y: 0, width: square, height: square).fill()
      CGRect(x: square, y: square, width: square, height: square).fill()
      return true
    }
  }
}
