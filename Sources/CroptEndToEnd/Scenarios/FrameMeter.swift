import AppKit

@testable import CroptApp

/// Drags on the Board once for each frame of the display, and measures what a frame costs.
///
/// Frames lost later, by the graphics hardware or the window server, do not show here.
@MainActor
final class FrameMeter {
  private static let duration = 2.0

  private let canvas: BoardCanvas
  private var start = CGPoint.zero
  private var work: [Double] = []
  private var moments: [Double] = []
  private var frame = 0.0

  init(_ canvas: BoardCanvas) { self.canvas = canvas }

  /// Moves the pointer in curves around `point` of the screen, and gives the times in words.
  func drag(from point: CGPoint, in window: NSWindow) async throws -> String {
    start = window.convertPoint(fromScreen: point)
    guard let press = event(.leftMouseDown, at: start) else { throw Failure("no event") }
    canvas.mouseDown(with: press)
    let link = canvas.displayLink(target: self, selector: #selector(tick(_:)))
    let used = Computing.mainThreadTime
    link.add(to: .main, forMode: .common)
    try await Task.sleep(for: .seconds(Self.duration))
    link.invalidate()
    let perFrame = (Computing.mainThreadTime - used) / Double(max(1, work.count))
    if let release = event(.leftMouseUp, at: start) { canvas.mouseUp(with: release) }
    guard work.count > 10 else { throw Failure("macOS gave only \(work.count) frames") }

    let sorted = work.sorted()
    let gaps = zip(moments.dropFirst(), moments).map { $0 - $1 }
    let late = gaps.count { $0 > frame * 1.5 }
    func milliseconds(_ seconds: Double) -> String {
      (seconds * 1000).formatted(.number.precision(.fractionLength(2))) + " ms"
    }
    return "\(Int((1 / frame).rounded())) Hz, \(late) of \(gaps.count) frames late, "
      + "a drag event with its layout p50 \(milliseconds(sorted[sorted.count / 2])), "
      + "p95 \(milliseconds(sorted[sorted.count * 95 / 100])), "
      + "max \(milliseconds(sorted[sorted.count - 1])), "
      + "all of the main thread \(milliseconds(perFrame)) for each frame"
  }

  @objc private func tick(_ link: CADisplayLink) {
    let begin = CACurrentMediaTime()
    frame = link.duration
    moments.append(link.timestamp)
    let time = Double(moments.count) * link.duration
    let place = CGPoint(x: start.x + sin(time * 3) * 300, y: start.y + sin(time * 5) * 150)
    guard let drag = event(.leftMouseDragged, at: place) else { return }
    canvas.mouseDragged(with: drag)
    unsafe canvas.window?.layoutIfNeeded()
    CATransaction.flush()
    work.append(CACurrentMediaTime() - begin)
  }

  private func event(_ type: NSEvent.EventType, at place: CGPoint) -> NSEvent? {
    NSEvent.mouseEvent(
      with: type, location: place, modifierFlags: [], timestamp: CACurrentMediaTime(),
      windowNumber: unsafe canvas.window?.windowNumber ?? 0, context: nil, eventNumber: 0,
      clickCount: 1, pressure: 1)
  }
}
