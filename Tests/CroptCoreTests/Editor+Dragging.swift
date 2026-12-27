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

  /// Presses at the first point, goes through all the others and releases.
  func drag(along points: [CGPoint]) {
    guard let first = points.first, press(at: first, tolerance: 2) else { return }
    for point in points.dropFirst() { drag(to: point) }
    release()
  }
}
