import CoreGraphics
import CroptCore

extension Editor {
  /// Presses at `start`, drags to `end` and releases, as a hand that misses by 2 pixels at most.
  func drag(from start: CGPoint, to end: CGPoint) {
    guard press(at: start, tolerance: 2) else { return }
    drag(to: CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2))
    drag(to: end)
    release()
  }
}
